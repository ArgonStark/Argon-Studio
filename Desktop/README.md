# Argon Studio desktop companion

A small, local editor for portable projects. The companion uses Python, Tk and Pillow for the window and graphics. It calls the same Rust library as the Mac editor for timing, screen framing, analysis, motion and effects. Rebuild the shared library when upgrading either editor.

## Run on Windows

Install Python 3.12 with Tcl/Tk and pip, stable Rust with Cargo, the native MSVC build tools and FFmpeg with FFprobe. Start in the repository root in PowerShell. Read [the launcher](start.ps1) before you run it. It installs the Python dependencies in the project and builds the local Rust DLL.

```powershell
.\Desktop\start.ps1
```

To run the individual steps or when script execution is restricted, use the following commands.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r Desktop\requirements.txt
cargo build --release --locked --offline
.\.venv\Scripts\python.exe Desktop\check.py
.\.venv\Scripts\python.exe Desktop\studio.py --check
.\.venv\Scripts\python.exe Desktop\studio.py
```

On a Mac with Python 3.12 and Tk, use the same commands with `python3.12` and `.venv/bin/python`.

## Exchange a project

1. From the native Mac editor, save a portable folder with its media. Copy the whole folder to a new location. Preserve the original.
2. Open `Project.argon` in the companion. Absolute media paths are disabled here. Add footage, create a draft from lines of text, edit timing and captions, add motion or an effect and save to a new portable folder.
3. Open the saved copy on the original Mac for detailed editing. Inspect typography, timing, grading and the final mix. Compare with the original before delivery.

## Edit a product walkthrough

Select a shot. Open **Focus**. Choose **Pick on source** and click the control in the opening frame, or enter its center as percentages from the left and top. Adjust the heading, brand, zoom and accent, then choose **Apply focus**. The preview includes the full view and detail. The desktop preview shows the opening frame before extra layers or mix. Check the export to see the pointers and character artwork. **Remove** disables the inset on that shot.

Reordering moves linked artwork, pointers and generated cues. Splitting creates another linked pose on the new shot. A pointer or sound starts on the segment where its cue falls. Deleting a shot removes its linked overlays and generated cue instances. Manual audio stays on its own clock. A replacement script clears the previous generated cues. Undo or reopen your saved copy if needed.

The Mac app and companion use the same Rust calculations for four output shapes. A shared control point can move within the canvas when you reframe. The companion has a local timeline, waveform and beat tools, an offline prompt and song catalog, basic looks and MP4/SRT output. Advanced keyframes, speed ramps, detailed grades, transition rendering, caption design and mix behavior can differ. Finish advanced projects on macOS. The companion does not include the native Keychain, AI connections, Codex, live repository sync or the Mac project database. Save your session explicitly.
