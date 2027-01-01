"""Local desktop companion for portable Argon Studio projects."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import threading
import tkinter as tk
from copy import deepcopy
from pathlib import Path
from queue import Empty, Queue
from tempfile import TemporaryDirectory
from tkinter import filedialog as fd
from tkinter import messagebox as msg
from tkinter import ttk

from links import align, limitations, split_linked
from PIL import Image, ImageTk

import engine as e

INK, PANEL, TILE, WHITE, DIM, MINT = (
    "#121316",
    "#1b1c20",
    "#292b31",
    "#f0f0f2",
    "#b2b6c0",
    "#83f0c6",
)
FACE = "Segoe UI" if sys.platform == "win32" else "Helvetica Neue"
BODY = (FACE, 11)


def color(frame):
    return frame.cget("bg")


def panel(host, bg=PANEL, **kw):
    return tk.Frame(host, bg=bg, **kw)


def label(frame, text="", size=11, tone=WHITE, weight="normal", **kw):
    return tk.Label(
        frame,
        text=text,
        bg=color(frame),
        fg=tone,
        font=(FACE, size, weight),
        anchor="w",
        **kw,
    )


def title(frame, text):
    label(frame, text, 13, WHITE, "bold").pack(anchor="w", pady=(8, 5))


def row(frame, **kw):
    bar = panel(frame, color(frame))
    bar.pack(fill="x", pady=4, **kw)
    return bar


def button(host, text, callback, main=False, side="left"):
    b = ttk.Button(
        host,
        text=text,
        command=callback,
        style="Mint.TButton" if main else "TButton",
        takefocus=True,
    )
    b.pack(side=side, padx=3, pady=2)
    return b


def field(host, default="", width=13):
    v = tk.StringVar(value=default)
    entry = tk.Entry(
        host,
        textvariable=v,
        bg=TILE,
        fg=WHITE,
        insertbackground=WHITE,
        relief="flat",
        font=BODY,
        width=width,
    )
    entry.pack(fill="x", ipady=5, pady=3)
    return v


def textfield(host, lines):
    box = tk.Text(
        host,
        height=lines,
        wrap="word",
        font=BODY,
        width=15,
        bg=TILE,
        fg=WHITE,
        insertbackground=MINT,
        relief="flat",
        padx=8,
        pady=7,
        selectbackground="#296b58",
        undo=True,
    )
    box.pack(fill="x", pady=4)
    return box


def dropdown(host, text, items):
    line = row(host)
    if text:
        label(line, text, tone=DIM).pack(side="left")
    items = list(items)
    val = tk.StringVar(value=str(items[0]))
    box = ttk.Combobox(
        line, textvariable=val, values=list(items), state="readonly", width=15
    )
    box.pack(side="right", fill="x", expand=not text)
    return val


def scrolling(host, height=5):
    f = panel(host, color(host))
    f.pack(fill="both", expand=True, pady=4)
    b = tk.Listbox(
        f,
        height=height,
        width=12,
        bg=TILE,
        fg=WHITE,
        relief="flat",
        bd=0,
        font=BODY,
        exportselection=False,
        selectbackground="#295448",
        selectforeground=MINT,
        activestyle="none",
        highlightthickness=0,
    )
    sb = ttk.Scrollbar(f, command=b.yview)
    b.config(yscrollcommand=sb.set)
    sb.pack(side="right", fill="y")
    b.pack(fill="both", expand=True)
    return b


def key(box):
    return box.get("1.0", "end-1c").strip()


def write(box, txt):
    box.delete("1.0", "end")
    box.insert("1.0", txt)


def selected(box):
    return box.curselection()[0] if box.curselection() else -1


def activate(box, k):
    box.selection_clear(0, "end")
    if k >= 0 and k < box.size():
        box.select_set(k)
        box.see(k)


def open_movie(file):
    if file.suffix.lower() != ".mp4" or not file.is_file():
        raise ValueError("Choose an available MP4 preview.")
    if sys.platform == "win32":
        os.startfile(str(file))
    else:
        subprocess.Popen(
            ["open" if sys.platform == "darwin" else "xdg-open", str(file)]
        )


class Studio:
    def __init__(self, window, cache):
        self.window = window
        self.cache = cache
        self.core = e.Core()
        self.p = e.demo()
        self.history = []
        self.redo = []
        self.k = 0
        self.busy = False
        self.revision = 0
        self.dirty = False
        self.queue = Queue()
        self.status = tk.StringVar(
            value="Local session · Save a portable folder to keep your work."
        )
        self.catalog = json.loads(
            (e.ROOT / "Prompts" / "catalog.json").read_text(encoding="utf-8")
        )
        self.tracks = json.loads((e.RES / "SongIndex.json").read_text(encoding="utf-8"))
        self.tracks = list(
            {(a["title"], a["artist"]): a for a in reversed(self.tracks)}.values()
        )[::-1]
        self.master = None
        self.render_id = 0
        window.title("Argon Studio  ·  Desktop companion")
        window.configure(bg=INK)
        window.geometry(
            f"{min(1390, window.winfo_screenwidth() - 44)}x{min(870, window.winfo_screenheight() - 94)}"
        )
        window.minsize(1050, 675)
        window.option_add("*Font", BODY)
        style = ttk.Style()
        style.theme_use("clam")
        style.configure(
            ".", background=PANEL, foreground=WHITE, borderwidth=0, font=BODY
        )
        style.configure(
            "TButton",
            background=TILE,
            foreground=WHITE,
            padding=(8, 6),
            focuscolor="#457564",
        )
        style.map(
            "TButton",
            background=[("active", "#37564d")],
            foreground=[("active", WHITE)],
        )
        style.configure(
            "Mint.TButton",
            background=MINT,
            foreground=INK,
            padding=(10, 6),
            font=(FACE, 11, "bold"),
        )
        style.map(
            "Mint.TButton",
            background=[("active", "#aff9dc")],
            foreground=[("active", INK)],
        )
        style.map(
            "TCombobox",
            fieldbackground=[("readonly", TILE)],
            foreground=[("readonly", WHITE)],
            selectbackground=[("readonly", TILE)],
            selectforeground=[("readonly", WHITE)],
        )
        style.configure("TCombobox", arrowcolor=MINT, padding=3)
        style.configure("TNotebook", background=PANEL, borderwidth=0)
        style.configure("TNotebook.Tab", background=TILE, padding=(9, 8))
        style.map(
            "TNotebook.Tab",
            background=[("selected", "#284039")],
            foreground=[("selected", MINT)],
        )
        style.configure(
            "TScrollbar", background="#42454b", troughcolor=INK, arrowcolor=DIM
        )
        style.map("TCheckbutton", background=[("active", PANEL)])
        window.option_add("*TCombobox*Listbox.background", TILE)
        window.option_add("*TCombobox*Listbox.foreground", WHITE)
        self.layout()
        self.refresh()
        self.browse()
        self.drain()
        window.protocol("WM_DELETE_WINDOW", self.close)
        window.report_callback_exception = self.problem
        mod = "Command" if sys.platform == "darwin" else "Control"
        for letter, func in (
            ("s", self.save),
            ("o", self.load),
            ("i", self.import_files),
            ("e", self.export),
        ):
            window.bind(f"<{mod}-{letter}>", lambda event, f=func: f())

    def layout(self):
        top = panel(self.window, padx=12, pady=9)
        top.pack(fill="x")
        label(top, "///", 18, MINT, "bold").pack(side="left")
        label(top, "  Argon Studio   ", 16, WHITE, "bold").pack(side="left")
        for caption, func in (
            ("New", self.new),
            ("Open", self.load),
            ("Save copy", self.save),
            ("Import", self.import_files),
            ("Undo", self.undo),
            ("Redo", self.forward),
        ):
            button(top, caption, func)
        button(top, "Export", self.export, True, "right")
        button(top, "Play master", self.play, side="right")
        bottom = panel(self.window, padx=10, pady=7)
        bottom.pack(side="bottom", fill="x")
        label(bottom, textvariable=self.status, tone=DIM).pack(
            side="left", fill="x", expand=True
        )
        self.total = label(bottom, tone=MINT, weight="bold")
        self.total.pack(side="right")
        base = panel(self.window, INK)
        base.pack(fill="both", expand=True)
        base.grid_columnconfigure(0, weight=0, minsize=280)
        base.grid_columnconfigure(1, weight=1, minsize=385)
        base.grid_columnconfigure(2, weight=0, minsize=290)
        base.grid_rowconfigure(0, weight=1)
        left = panel(base, padx=12, pady=9)
        left.grid(row=0, column=0, sticky="nsew", pady=2)
        self.tabs = ttk.Notebook(left)
        self.tabs.pack(fill="both", expand=True)
        b = panel(self.tabs, padx=6)
        self.tabs.add(b, text="Script")
        title(b, "Local first cut")
        label(
            b,
            "Write a caption per line. Your visuals are used in bin order. This replaces the picture edit, layers, generated sound and timed captions.",
            wraplength=245,
            justify="left",
            tone=DIM,
        ).pack(anchor="w")
        self.script = textfield(b, 5)
        self.span = dropdown(b, "Seconds / line", ["3", "2", "4", "5", "7"])
        button(row(b), "Build first cut", self.cut, True)
        title(b, "Media bin")
        self.files = scrolling(b)
        button(row(b), "Append selected", self.append)
        c = panel(self.tabs, padx=6)
        self.tabs.add(c, text="Library")
        self.kind = dropdown(c, "", ["Prompts", "Studies", "Song names"])
        self.query = field(c)
        self.kind.trace_add("write", self.browse)
        self.query.trace_add("write", self.browse)
        self.gallery = scrolling(c, 6)
        self.gallery.bind("<<ListboxSelect>>", self.detail)
        self.poster = label(c)
        self.poster.pack()
        self.example = textfield(c, 6)
        tools = row(c)
        button(tools, "Preview", self.watch)
        button(tools, "Copy", self.copy)
        button(tools, "Apply look", self.look)
        d = panel(self.tabs, padx=6)
        self.tabs.add(d, text="Motion")
        title(d, "Rust animation")
        label(
            d,
            "Scenes append to the timeline. Graphics go over the selected shot.",
            wraplength=235,
            justify="left",
            tone=DIM,
        ).pack(anchor="w")
        self.style = dropdown(d, "", e.SCENES)
        self.color = dropdown(
            d,
            "Palette",
            ["Verdigris", "Midnight", "Violet", "Studio paper", "Monochrome"],
        )
        self.anim_time = dropdown(d, "Seconds", ["3", "1", "2", "4", "6", "8"])
        self.art = label(d)
        self.art.pack(pady=8)
        self.style.trace_add("write", self.swatch)
        self.color.trace_add("write", self.swatch)
        self.swatch()
        button(row(d), "Render animation", self.motion, True)
        title(d, "Graphics and overlays")
        self.layers = scrolling(d)
        button(row(d), "Remove layer", self.delete_layer)
        middle = panel(base, INK, padx=15, pady=8)
        middle.grid(row=0, column=1, sticky="nsew")
        self.heading = label(middle, size=14, weight="bold")
        self.heading.pack(fill="x", pady=8)
        self.viewport = tk.Canvas(
            middle, bg="#08090b", width=260, height=138, highlightthickness=0
        )
        self.viewport.pack(fill="both", expand=True)
        self.viewport.bind("<Configure>", lambda _ev: self.show_frame())
        self.frame = None
        label(
            middle,
            "Shot opening   ·   Export for the full mix and layers",
            size=10,
            tone=DIM,
        ).pack(anchor="center", pady=6)
        menu = row(middle)
        label(menu, "Timeline", 13, WHITE, "bold").pack(side="left")
        for caption, func in [
            ("Remove", self.remove),
            ("Down", lambda: self.move(1)),
            ("Up", lambda: self.move(-1)),
            ("Split", self.split),
        ]:
            button(menu, caption, func, side="right")
        self.shots = scrolling(middle, 7)
        self.shots.bind("<<ListboxSelect>>", self.select)
        right = panel(base, padx=12, pady=9)
        right.grid(row=0, column=2, sticky="nsew", pady=2)
        notes = ttk.Notebook(right)
        notes.pack(fill="both", expand=True)
        f = panel(notes, padx=7)
        notes.add(f, text="Shot")
        title(f, "Caption")
        self.caption = textfield(f, 3)
        self.fields = {}
        for k, v in (
            ("start", "Source in"),
            ("seconds", "Length"),
            ("speed", "Speed"),
            ("gain", "Source gain"),
        ):
            line = row(f)
            label(line, v, tone=DIM).pack(side="left")
            x = panel(line)
            x.pack(side="right")
            self.fields[k] = field(x, width=10)
        for k, name, values in (
            ("grade", "Grade", e.GRADES),
            ("motion", "Motion", e.MOVES),
            ("transition", "In", e.TRANSITIONS),
        ):
            self.fields[k] = dropdown(f, name, values)
        button(row(f), "Apply shot", self.apply, True)
        label(
            f,
            "A saved subtitle track takes priority over shot captions. Use Project to switch.",
            wraplength=240,
            justify="left",
            tone=DIM,
        ).pack(anchor="w", pady=6)
        f = panel(notes, padx=7)
        notes.add(f, text="Focus")
        title(f, "Screen detail")
        label(f, "Heading", tone=DIM).pack(anchor="w")
        self.step_name = field(f, width=18)
        label(f, "Brand", tone=DIM).pack(anchor="w")
        self.step_brand = field(f, width=18)
        self.positions = {}
        for name, keyname in [
            ("Left %", "x"),
            ("Top %", "y"),
            ("Zoom", "magnification"),
            ("Color", "accent"),
        ]:
            q = row(f)
            label(q, name, tone=DIM).pack(side="left")
            box = panel(q)
            box.pack(side="right")
            self.positions[keyname] = field(box, width=10)
        self.outline = tk.BooleanVar(value=True)
        ttk.Checkbutton(f, text="Outline", variable=self.outline).pack(
            anchor="w", pady=6
        )
        button(row(f), "Pick on source…", self.point_to)
        controls = row(f)
        button(controls, "Apply focus", self.apply_focus, True)
        button(controls, "Remove", lambda: self.apply_focus(clear=True))
        label(
            f,
            "Select the center of the control. The same spot appears in the close-up.",
            tone=DIM,
            wraplength=203,
            justify="left",
        ).pack(anchor="w", pady=8)
        f = panel(notes, padx=7)
        notes.add(f, text="Audio")
        title(f, "Tracks")
        self.mixer = scrolling(f, 4)
        self.mixer.bind("<<ListboxSelect>>", self.active_track)
        self.role = dropdown(f, "Role", ["Music", "Effect", "Voice"])
        self.audioFields = {}
        for name in ("gain", "offset", "trim"):
            line = row(f)
            label(line, name.title(), tone=DIM).pack(side="left")
            x = panel(line)
            x.pack(side="right")
            self.audioFields[name] = field(x, width=10)
        bar = row(f)
        button(bar, "Set levels", self.mix)
        button(bar, "Remove", self.delete_track)
        button(row(f), "Snap cuts to beats", self.snap)
        self.fx = dropdown(f, "Effect", e.FOLEY)
        button(row(f), "Add to shot", self.foley, True)
        f = panel(notes, padx=7)
        notes.add(f, text="Project")
        title(f, "Project name")
        self.name = field(f)
        self.ratio = dropdown(f, "Aspect", e.RATIOS)
        self.fps = dropdown(f, "FPS", e.RATES)
        self.edge = dropdown(f, "Size", [720, 360, 540, 1080, 2160])
        self.flags = {}
        for k, title_text in (
            ("burn", "Burn captions"),
            ("backdrop", "Caption backdrop"),
            ("fit", "Keep full frame"),
            ("duck", "Duck music for speech"),
        ):
            self.flags[k] = tk.BooleanVar()
            ttk.Checkbutton(f, text=title_text, variable=self.flags[k]).pack(
                anchor="w", pady=4
            )
        button(row(f), "Apply settings", self.settings, True)
        button(row(f), "Use shot captions", self.reset_subtitles)
        label(
            f,
            "All work stays on this device. Save copy includes the media. An export creates a new folder with MP4, captions, credits and post text.",
            wraplength=235,
            justify="left",
            tone=DIM,
        ).pack(anchor="w", pady=12)

    def problem(self, typ, exc, tb):
        if "--check" in sys.argv:
            raise exc
        msg.showerror("Argon Studio", str(exc))

    def mutate(self, p, k=None):
        if self.busy:
            raise ValueError("Wait for the current task.")
        if p["clips"] != self.p["clips"]:
            p = deepcopy(p)
            align(self.core, p, self.p["clips"])
        e.validate(p)
        self.history = (self.history + [(self.p, self.k)])[-45:]
        self.redo = []
        self.dirty = True
        self.p = p
        if k is not None:
            self.k = k
        self.refresh()

    def undo(self):
        if self.history and not self.busy:
            self.redo.append((self.p, self.k))
            self.p, self.k = self.history.pop()
            self.dirty = True
            self.refresh()

    def forward(self):
        if self.redo and not self.busy:
            self.history.append((self.p, self.k))
            self.p, self.k = self.redo.pop()
            self.dirty = True
            self.refresh()

    def async_task(self, title, work, callback):
        if self.busy:
            raise ValueError("A task is in progress.")
        self.status.set(title)
        self.busy = True

        def runner():
            try:
                result = work()
                self.queue.put(("done", callback, result))
            except (
                ValueError,
                KeyError,
                TypeError,
                IndexError,
                OSError,
                RuntimeError,
                OverflowError,
                subprocess.SubprocessError,
            ) as exc:
                self.queue.put(("error", None, str(exc)))

        threading.Thread(target=runner, daemon=True).start()

    def report(self, message):
        self.queue.put(("status", None, message))

    def drain(self):
        try:
            while True:
                action, fn, data = self.queue.get_nowait()
                if action == "status":
                    self.status.set(data)
                elif action == "frame":
                    if fn == self.revision:
                        self.frame = data
                        self.show_frame()
                elif action == "skip":
                    if fn == self.revision:
                        self.status.set(data)
                elif action == "error":
                    self.busy = False
                    self.status.set("Task stopped")
                    raise ValueError(data)
                else:
                    self.busy = False
                    self.status.set("Ready")
                    fn(data)
        except Empty:
            pass
        finally:
            self.window.after(70, self.drain)

    def refresh(self):
        p = self.p
        self.heading.config(
            text=f"{p['name'][:32]}   ·   {p['ratio']}   {p.get('rate', 24)} fps"
        )
        self.name.set(p["name"])
        self.ratio.set(p["ratio"])
        self.fps.set(p.get("rate", 24))
        for k, v in self.flags.items():
            v.set(p[k])
        for box in (self.shots, self.mixer, self.files, self.layers):
            box.delete(0, "end")
        bounds = self.core.boundaries(p["clips"])
        self.total.config(
            text=f"{len(p['clips'])} shots   ·   {bounds[-1]:.2f} s   ·   {len(p['sounds'])} audio"
        )
        self.k = min(max(self.k, 0), len(p["clips"]) - 1)
        for i, c in enumerate(p["clips"]):
            word = c["caption"] or e.source(c["asset"]["path"]).name
            self.shots.insert(
                "end",
                f"  {i + 1:02}    {bounds[i]:06.2f}     {c['seconds']:.2f}s    {word[:74]}",
            )
        for a in p["media"]:
            self.files.insert(
                "end", "  " + a["kind"].title() + "    " + e.source(a["path"]).name[:36]
            )
        for s in p["sounds"]:
            self.mixer.insert(
                "end", f"  {s['role']}   {s['offset']:.1f}s  ·  {s['bpm']:.0f} bpm"
            )
        for l in p["layers"]:
            self.layers.insert(
                "end", f"  {l['start']:.1f}s  ·  {l['text'] or 'Overlay'}"
            )
        activate(self.shots, self.k)
        activate(self.mixer, 0)
        activate(self.files, 0)
        self.select()
        self.active_track()

    def select(self, _ev=None):
        k = selected(self.shots)
        if k < 0 or k >= len(self.p["clips"]):
            return self.clear_preview()
        self.k = k
        c = self.p["clips"][k]
        write(self.caption, c["caption"])
        d = c.get("detail") or {}
        self.step_name.set(d.get("heading", f"Step {k + 1}"))
        self.step_brand.set(d.get("brand", self.p.get("brandName") or ""))
        self.outline.set(d.get("outline", True))
        for axis in ("x", "y"):
            self.positions[axis].set(
                f"{100 * d.get(axis, 0.5):.5f}".rstrip("0").rstrip(".")
            )
        self.positions["magnification"].set(d.get("magnification", 2.8))
        self.positions["accent"].set(d.get("accent", "83F0C6"))
        for name, v in self.fields.items():
            v.set(c[name])
        self.revision += 1
        n = self.revision
        p = self.p

        def frame():
            try:
                self.queue.put(("frame", n, e.thumb(p, c, core=self.core)))
            except (
                ValueError,
                KeyError,
                TypeError,
                IndexError,
                OSError,
                RuntimeError,
                OverflowError,
                subprocess.SubprocessError,
            ) as exc:
                self.queue.put(("skip", n, "Preview · " + str(exc)[:150]))

        self.window.after(
            85,
            lambda: (
                threading.Thread(target=frame, daemon=True).start()
                if n == self.revision
                else None
            ),
        )

    def clear_preview(self):
        self.revision += 1
        self.frame = None
        self.viewport.delete("all")
        write(self.caption, "")

    def show_frame(self):
        self.viewport.delete("all")
        w, h = self.viewport.winfo_width(), self.viewport.winfo_height()
        if self.frame is None or min(w, h) < 3:
            self.viewport.create_text(
                w / 2,
                h / 2,
                text="Import a clip or add a motion scene",
                fill=DIM,
                font=BODY,
            )
        else:
            iw, ih = self.frame.size
            scale = min(w / iw, h / ih)
            preview = self.frame.resize(
                (max(1, int(iw * scale)), max(1, int(ih * scale))),
                Image.Resampling.LANCZOS,
            )
            self.picture = ImageTk.PhotoImage(preview)
            self.viewport.create_image(w / 2, h / 2, image=self.picture)

    def require(self):
        if self.k < 0:
            raise ValueError("Select a shot first.")

    def apply(self):
        self.require()
        p = deepcopy(self.p)
        c = p["clips"][self.k]
        c["caption"] = key(self.caption)
        for name, x in self.fields.items():
            c[name] = (
                float(x.get())
                if name in ("start", "seconds", "speed", "gain")
                else x.get()
            )
        self.mutate(p)

    def point_to(self):
        self.require()
        selected = self.p["clips"][self.k]

        def choose(img):
            if self.k < 0 or selected != self.p["clips"][self.k]:
                return
            modal = tk.Toplevel(self.window)
            modal.title("Click the control to magnify")
            modal.configure(bg=PANEL)
            preview = ImageTk.PhotoImage(img)
            canvas = tk.Canvas(
                modal, width=img.width, height=img.height, highlightthickness=0
            )
            canvas.preview = preview
            canvas.create_image(0, 0, anchor="nw", image=preview)
            canvas.pack()

            def pick(event):
                self.positions["x"].set(f"{event.x / img.width * 100:.4f}")
                self.positions["y"].set(f"{event.y / img.height * 100:.4f}")
                modal.destroy()

            canvas.bind("<Button-1>", pick)
            modal.bind("<Escape>", lambda _evt: modal.destroy())
            modal.transient(self.window)
            modal.grab_set()

        self.async_task(
            "Loading source frame", lambda: e.focus_source(selected), choose
        )

    def apply_focus(self, clear=False):
        self.require()
        p = deepcopy(self.p)
        c = p["clips"][self.k]
        if clear:
            c.pop("detail", None)
        else:
            c["detail"] = {
                "heading": self.step_name.get().strip(),
                "brand": self.step_brand.get().strip(),
                "x": e.num(self.positions["x"].get(), 0, 100) / 100,
                "y": e.num(self.positions["y"].get(), 0, 100) / 100,
                "magnification": e.num(self.positions["magnification"].get(), 1, 8),
                "accent": self.positions["accent"].get().strip().lstrip("#"),
                "outline": self.outline.get(),
            }
        self.mutate(p)

    def settings(self):
        p = deepcopy(self.p)
        p.update(
            name=self.name.get() or "Untitled",
            ratio=self.ratio.get(),
            rate=int(self.fps.get()),
        )
        for k, v in self.flags.items():
            p[k] = v.get()
        self.mutate(p)

    def reset_subtitles(self):
        self.mutate({**self.p, "cues": []})

    def cut(self):
        self.mutate(e.draft(self.p, key(self.script), float(self.span.get())), 0)

    def move(self, delta):
        self.require()
        k = self.k + delta
        if 0 <= k < len(self.p["clips"]):
            p = deepcopy(self.p)
            p["clips"].insert(k, p["clips"].pop(self.k))
            self.mutate(p, k)

    def split(self):
        self.require()
        p = deepcopy(self.p)
        c = p["clips"][self.k]
        if c["seconds"] < 0.2 or c.get("endSpeed", c["speed"]) != c["speed"]:
            raise ValueError("Use a longer constant-speed shot for splitting.")
        c["seconds"] *= 0.5
        second = deepcopy(c)
        second.update(id=e.uid(), transition="Cut")
        if c["asset"]["kind"] == "video":
            second["start"] += c["seconds"] * c["speed"]
        p["clips"].insert(self.k + 1, second)
        split_linked(p, c["id"], second["id"], c["seconds"])
        self.mutate(p, self.k + 1)

    def remove(self):
        self.require()
        p = deepcopy(self.p)
        p["clips"].pop(self.k)
        self.mutate(p)

    def append(self):
        i = selected(self.files)
        if i >= 0:
            self.accept([self.p["media"][i]])

    def import_files(self):
        paths = fd.askopenfilenames(title="Import authorized media")
        if paths:
            self.async_task(
                "Checking source files",
                lambda: [e.probe(Path(f)) for f in paths],
                self.accept,
            )

    def accept(self, assets):
        p = deepcopy(self.p)
        for a in assets:
            if not any(v["id"] == a["id"] for v in p["media"]):
                p["media"].append(a)
            if a["kind"] == "audio":
                p["sounds"].append(
                    {
                        "id": e.uid(),
                        "asset": a,
                        "role": "Music",
                        "gain": 0.25,
                        "offset": 0,
                        "trim": 0,
                        "denoise": False,
                        "license": "",
                        "bpm": 0,
                        "peaks": [],
                        "beats": [],
                    }
                )
            else:
                p["clips"].append(
                    e.shot(a, length=3 if a["kind"] == "image" else a["length"])
                )
        self.mutate(p, len(p["clips"]) - 1)

    def active_track(self, _ev=None):
        k = selected(self.mixer)
        if 0 <= k < len(self.p["sounds"]):
            s = self.p["sounds"][k]
            self.role.set(s["role"])
            for name, x in self.audioFields.items():
                x.set(s[name])

    def mix(self):
        k = selected(self.mixer)
        if k < 0:
            return
        p = deepcopy(self.p)
        s = p["sounds"][k]
        s["role"] = self.role.get()
        for name, x in self.audioFields.items():
            s[name] = float(x.get())
        self.mutate(p)
        activate(self.mixer, k)
        self.active_track()

    def delete_track(self):
        k = selected(self.mixer)
        if k >= 0:
            p = deepcopy(self.p)
            p["sounds"].pop(k)
            self.mutate(p)

    def delete_layer(self):
        k = selected(self.layers)
        if k >= 0:
            p = deepcopy(self.p)
            p["layers"].pop(k)
            self.mutate(p)

    def snap(self):
        i = selected(self.mixer)
        if i < 0:
            return
        p = deepcopy(self.p)
        s = p["sounds"][i]

        def finish(result):
            s["peaks"], s["beats"], s["bpm"] = result
            beats = [
                t + s["offset"] - s["trim"]
                for t in s["beats"]
                if t + s["offset"] > s["trim"]
            ]
            for c, new in zip(p["clips"], self.core.snap(p["clips"], beats)):
                c["seconds"] = new
            self.mutate(p)

        self.async_task(
            "Finding transients",
            lambda: self.core.analyze(e.source(s["asset"]["path"])),
            finish,
        )

    def foley(self):
        self.require()
        n = e.FOLEY.index(self.fx.get())
        seconds = [0.52, 0.19, 0.78, 0.48, 0.74, 4, 4, 2.6, 4, 0.4, 0.21, 0.65][n]
        pos = self.core.boundaries(self.p["clips"])[self.k]

        def finish(a):
            p = deepcopy(self.p)
            p["media"].append(a)
            p["sounds"].append(
                {
                    "id": e.uid(),
                    "asset": a,
                    "role": "Effect",
                    "gain": 0.25,
                    "offset": pos,
                    "trim": 0,
                    "denoise": False,
                    "license": "Argon Studio · " + e.FOLEY[n],
                    "peaks": [],
                    "beats": [],
                    "bpm": 0,
                }
            )
            self.mutate(p)

        self.async_task(
            "Creating effect", lambda: self.core.effect(self.cache, n, seconds), finish
        )

    def browse(self, *_):
        if not hasattr(self, "gallery"):
            return
        items = (
            self.catalog["styles"]
            if self.kind.get() == "Prompts"
            else self.catalog["library"]
            if self.kind.get() == "Studies"
            else self.tracks
        )
        words = self.query.get().casefold().split()
        self.items = [
            c
            for c in items
            if all(w in json.dumps(c, ensure_ascii=False).casefold() for w in words)
        ]
        self.gallery.delete(0, "end")
        for c in self.items:
            self.gallery.insert(
                "end",
                "  " + c["title"] + "  ·  " + c.get("artist", c.get("category", "")),
            )
        activate(self.gallery, 0)
        self.detail()

    def current(self):
        index = selected(self.gallery)
        return self.items[index] if index >= 0 else None

    def detail(self, _ev=None):
        c = self.current()
        self.poster.configure(image="")
        if not c:
            write(self.example, "No match.")
            return
        if "artist" in c:
            write(
                self.example,
                f"{c['title']} — {c['artist']}\n{c['platform']} · {c['observed']}\n{c['note']}\n{c['source']}\nName only. Import your authorized file separately.",
            )
            return
        image = Image.open(e.card_media(c))
        image.thumbnail((246, 134))
        self.gallery_img = ImageTk.PhotoImage(image)
        self.poster.configure(image=self.gallery_img)
        write(self.example, c["template"] + "\n\n" + c["check"])

    def copy(self):
        self.window.clipboard_clear()
        self.window.clipboard_append(key(self.example))
        self.status.set("Copied to clipboard")

    def watch(self):
        card = self.current()
        if card and "artist" not in card:
            open_movie(e.card_media(card, True))
        else:
            self.status.set("Song names include a source. No tracks are bundled.")

    def look(self):
        self.require()
        look = (self.current() or {}).get("look")
        if not look:
            raise ValueError(
                "This card has no one-click look. Copy the editing instructions instead."
            )
        if (
            look["grade"] not in e.GRADES
            or look["camera"] not in e.MOVES
            or look["transition"] not in e.TRANSITIONS
        ):
            raise ValueError("Open the Mac app to apply this look.")
        p = deepcopy(self.p)
        p["ratio"] = look["ratio"]
        p["clips"][self.k].update(
            grade=look["grade"],
            motion=look["camera"],
            transition=look["transition"] if self.k else "Cut",
        )
        self.mutate(p)

    def palette_index(self):
        return ["Midnight", "Verdigris", "Violet", "Studio paper", "Monochrome"].index(
            self.color.get()
        )

    def swatch(self, *_):
        raw = self.core.paint(
            238, 134, 0.6, e.SCENES.index(self.style.get()), self.palette_index()
        )
        self.poster_img = ImageTk.PhotoImage(Image.frombytes("RGBA", (238, 134), raw))
        self.art.configure(image=self.poster_img)

    def motion(self):
        n = e.SCENES.index(self.style.get())
        pal = self.palette_index()
        seconds = float(self.anim_time.get())
        p = deepcopy(self.p)
        if n >= 4:
            self.require()
        index = self.k

        def finish(a):
            if n < 4:
                self.accept([a])
                return
            t = self.core.boundaries(p["clips"])[index]
            p["media"].append(a)
            p["layers"].append(
                {
                    "id": e.uid(),
                    "asset": a,
                    "text": "",
                    "start": t,
                    "duration": seconds,
                    "x": 0.5,
                    "y": 0.5,
                    "endX": 0.5,
                    "endY": 0.5,
                    "size": 1,
                    "opacity": 1,
                    "visible": True,
                    "fade": False,
                }
            )
            self.mutate(p)

        self.async_task(
            "Rendering scene",
            lambda: e.animate(
                self.core,
                self.cache,
                n,
                seconds,
                p["ratio"],
                p.get("rate", 24),
                720,
                pal,
                self.report,
            ),
            finish,
        )

    def ready(self):
        if self.busy:
            raise ValueError("Finish the current import or render first.")
        return not self.dirty or msg.askyesno(
            "Argon Studio", "Continue without saving your latest edit?"
        )

    def reset(self, p):
        self.p = p
        self.history = []
        self.redo = []
        self.k = 0
        self.dirty = False
        self.master = None
        write(self.script, "")
        self.refresh()

    def new(self):
        if self.ready():
            self.reset(e.blank())

    def load(self):
        if not self.ready():
            return
        name = fd.askopenfilename(
            title="Open a portable Argon folder",
            filetypes=[("Argon project", "*.argon")],
        )
        if name:
            self.reset(e.project(Path(name)))

    def new_folder(self, caption):
        target = fd.asksaveasfilename(
            title=caption, initialfile=caption, confirmoverwrite=False
        )
        if not target:
            return None
        path = Path(target)
        if path.exists():
            raise ValueError("Choose a new folder name.")
        return path

    def save(self):
        folder = self.new_folder("Argon Project")

        def finish(file):
            self.dirty = False
            self.status.set("Saved " + str(file))

        if folder:
            p = self.p
            self.async_task(
                "Copying portable media", lambda: e.save_portable(p, folder), finish
            )

    def export(self):
        if not self.p["clips"]:
            raise ValueError("Add your first shot.")
        notes = limitations(self.p)
        if notes and not msg.askokcancel(
            "Review portable render",
            "\n".join(notes)
            + "\n\nThe portable project retains the original settings. Export a desktop preview?",
        ):
            return
        folder = self.new_folder("Argon Output")
        if folder:
            p = self.p
            edge = int(self.edge.get())
            self.async_task(
                "Preparing output",
                lambda: e.export(self.core, p, folder, edge, self.report),
                self.deliver,
            )

    def deliver(self, movie):
        self.master = movie
        self.status.set("Export complete   ·   " + str(movie))

    def play(self):
        if not self.master:
            raise ValueError("Export a master first.")
        open_movie(self.master)

    def close(self):
        if self.ready():
            self.window.destroy()


def check(studio):
    import time

    def until(cond):
        deadline = time.monotonic() + 45
        while not cond():
            studio.window.update()
            time.sleep(0.02)
            if time.monotonic() > deadline:
                raise TimeoutError("The UI did not finish preparing media.")

    root = studio.window
    root.update()
    assert studio.shots.size() == 6 and studio.gallery.size() >= 41
    write(studio.script, "First light\nسلام دنیا")
    studio.cut()
    assert len(studio.p["clips"]) == 2
    studio.step_name.set("Select a title")
    studio.positions["x"].set("33")
    studio.apply_focus()
    assert studio.p["clips"][studio.k]["detail"]["x"] == 0.33
    studio.apply_focus(clear=True)
    assert "detail" not in studio.p["clips"][studio.k]
    studio.split()
    assert len(studio.p["clips"]) == 3
    studio.undo()
    studio.forward()
    studio.undo()
    studio.kind.set("Studies")
    assert studio.gallery.size() >= 419
    studio.kind.set("Song names")
    assert studio.gallery.size() >= 59
    studio.kind.set("Prompts")
    studio.query.set("walkthrough")
    assert studio.gallery.size() > 0
    studio.query.set("")
    studio.tabs.select(2)
    studio.style.set(e.SCENES[1])
    studio.anim_time.set("1")
    studio.motion()
    until(lambda: not studio.busy)
    assert len(studio.p["clips"]) == 3
    studio.foley()
    until(lambda: not studio.busy)
    assert studio.p["sounds"][-1]["role"] == "Effect"
    until(lambda: studio.frame is not None)
    folder = studio.cache / "Portable"
    saved = e.save_portable(studio.p, folder)
    studio.reset(e.project(saved))
    studio.tabs.select(0)
    root.update()
    assert studio.k == 0 and len(studio.p["clips"]) == 3
    # No microphone, desktop capture, system playback, network or key access.
    print(
        "Editor UI, story creation, library filters, undo, animation, effect and reload OK",
        root.winfo_width(),
        root.winfo_height(),
    )


def main():
    with TemporaryDirectory(prefix="argon-editor-") as temp:
        root = tk.Tk()
        if "--check" in sys.argv:
            root.withdraw()
        app = Studio(root, Path(temp))
        if "--check" in sys.argv:
            try:
                check(app)
            finally:
                root.destroy()
        else:
            root.mainloop()


if __name__ == "__main__":
    main()
