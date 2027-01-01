#!/usr/bin/env python3
"""Compile the public prompt directory without network access or dependencies."""
import argparse
import hashlib
import html
import json
import re
import subprocess
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROMPTS = ROOT / "Prompts"
RES = ROOT / "Sources/ArgonStudio/Resources"
PLACEHOLDERS = {"subject", "audience", "language", "seconds", "platform"}
GRADES = {"Original", "Solar dusk", "Glacial blue", "Lunar silver", "Archive 70",
          "Borealis", "Stellar bloom", "Amber glass"}
MOVES = {"Still", "Push in", "Pull out", "Pan left", "Pan right", "Rise", "Tilt down",
         "Quick punch", "Drift", "Arc pan", "Handheld", "Ease in", "Ease out", "Slow push", "Follow left"}
CUTS = {"Cut", "Fade", "White flash", "Wipe", "Slide", "Dissolve", "Iris reveal", "Whip", "Page",
        "Mirror", "Diagonal", "Blur", "Pixel", "Slide up", "Dip to black", "Center reveal", "Push right", "Zoom"}
RATIOS = {"9:16", "16:9", "4:5", "1:1"}
SIZE = {"jpg": 2_000_000, "mp4": 16_000_000}
def require(condition, error):
    if not condition:
        raise ValueError(error)

def slug(text):
    return re.sub("[^a-z0-9]+", "-", text.lower()).strip("-")

def plain(value, limit=500):
    return (isinstance(value, str) and 0 < len(value.strip()) <= limit
            and value == value.strip() and all(ch >= " " or ch == "\n" for ch in value)
            and not re.search(r"[\u202a-\u202e\u2066-\u2069]|~~~|"+chr(96)*3, value))

def escape(text):
    return re.sub(r"([\\\[\]*_|!#"+chr(96)+r"]) ", r"\\\1 ", html.escape(text)).replace("|","&#124;").replace("[","&#91;").replace("]","&#93;").replace("\n"," ")

def load_json(path):
    require(path.is_file() and not path.is_symlink(), f"Invalid source {path.name}")
    def unique(pairs):
        out={}
        for key, item in pairs:
            require(key not in out, f"{path.name} has a duplicate key")
            out[key]=item
        return out
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)

def validate(card, known):
    key=card["id"]
    require(isinstance(key,str) and re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*",key) and
            3 <= len(key)<=80 and not key.startswith("library-"), "Invalid id")
    fields={"title":140,"category":56,"summary":500,"author":70,"template":9000,"subject":240,"check":600}
    need=set(fields)|{"id","tags","example"}
    require(need<=card.keys() and not (card.keys()-need-{"look","mediaLicense","mediaCredit"}),
            f"Missing or unrecognized field in {key}")
    for field, limit in fields.items():
        value=card[field]
        require(plain(value,limit) and ("\n" not in value or field=="template"), f"{key} invalid {field}")
    require(isinstance(card["tags"],list) and 1<=len(card["tags"])<=16 and
            all(plain(t,45) and "\n" not in t for t in card["tags"]),f"Invalid tags in {key}")
    found=set(re.findall(r"{{(\w+)}}",card["template"]))
    rest=re.sub(r"{{(\w+)}}","",card["template"])
    require("subject" in found and found<=PLACEHOLDERS and "{" not in rest and "}" not in rest,
            f"Use the supported placeholders in {key}")
    if card["example"]=="custom":
        require(card.get("mediaLicense") in {"MIT","CC0-1.0","CC-BY-4.0"} and
                plain(card.get("mediaCredit"),450),f"Supply the media credit and license for {key}")
    else:
        require(card["example"] in known and not ({"mediaLicense","mediaCredit"}&card.keys()),f"Unknown example for {key}")
    if "look" in card:
        look=card["look"]
        require(set(look)=={"grade","camera","transition","ratio"} and look["grade"] in GRADES and
                look["camera"] in MOVES and look["transition"] in CUTS and look["ratio"] in RATIOS,
                f"Invalid controls in {key}")
    return card

def files(card):
    if card["example"]=="custom":
        return tuple(PROMPTS/"media"/(card["id"]+"."+ext) for ext in ["jpg","mp4"])
    return (RES/"Posters"/(card["example"]+".jpg"), RES/"Previews"/(card["example"]+".mp4"))

def fingerprint(path):
    ext=path.suffix[1:]
    require(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=SIZE[ext],f"Missing or invalid {path}")
    data=path.read_bytes()
    require(data[:3]==b"\xff\xd8\xff" if ext=="jpg" else data[4:8]==b"ftyp",f"Bad signature at {path.name}")
    return {"sha256":hashlib.sha256(data).hexdigest(), "bytes":len(data)}

def inspect(path):
    result=subprocess.run(["ffprobe","-v","error","-protocol_whitelist","file","-show_streams",
                           "-of","json",str(path)],capture_output=True,check=True,timeout=12)
    tracks=json.loads(result.stdout)["streams"]
    require(len(tracks)==1 and tracks[0]["codec_type"]=="video",f"{path} must be silent, single stream")
    codec=tracks[0]["codec_name"]
    require(codec==("h264" if path.suffix==".mp4" else "mjpeg"),f"Wrong stream format in {path}")
    require(24<=min(tracks[0]["width"],tracks[0]["height"]) and
            max(tracks[0]["width"],tracks[0]["height"])<=2048,f"Use a 2048 px or smaller preview for {path}")
    if path.suffix==".mp4":
        require(0.2<=float(tracks[0]["duration"])<=30,f"Choose a 0.2 to 30 second example for {path}")
    subprocess.run(["ffmpeg","-v","error","-xerror","-nostdin","-protocol_whitelist","file",
                    "-threads","1","-i",str(path),"-f","null","-"],check=True,timeout=35)

def enrich(card):
    image,video=files(card)
    return dict(card,poster=fingerprint(image),movie=fingerprint(video))

def basics(cards, scripts):
    result=[]
    for c in cards:
        demo=scripts[c["id"]]
        result.append(enrich({
            "id":"library-"+c["id"],"title":c["title"],"category":c["category"],
            "author":"Argon Studio","summary":c["detail"],"tags":[c["category"],c["id"]],
            "template":"My subject is {{subject}}. "+c["prompt"],
            "subject":demo["title"],"check":demo["beats"][-1],"example":c["id"]
        }))
    return result

def table(cards, prefix):
    rows=["| Example | Prompt | Use it for |","| --- | --- | --- |"]
    for c in cards:
        cover,clip=files(c)
        src=prefix+cover.relative_to(ROOT).as_posix()
        movie=prefix+clip.relative_to(ROOT).as_posix()
        href="./edits/"+c["id"]+".md"
        rows.append(f'| [<img src="{src}" width="130" alt="Style study">]({movie}) | [**{escape(c["title"])}**]({href}) | {escape(c["summary"])} |')
    return rows

def fenced(text):
    fence=chr(96)*3
    return [fence+"text",text,fence]

def entry(c):
    cover,movie=files(c)
    image="../../"+cover.relative_to(ROOT).as_posix()
    clip="../../"+movie.relative_to(ROOT).as_posix()
    lines=["[← Community Prompts](../README.md) · [Source JSON](../styles/"+c["id"]+".json)",
           "","# "+escape(c["title"]),"",escape(c["summary"]),"",
           f'[<img src="{image}" width="400" alt="Silent study">]({clip})',"",
           f"[Open silent example]({clip}) · {escape(c['category'])} · {escape(c['author'])}","",
           "## Copy this prompt","",*fenced(c["template"]),"","## Try it","",
           "Use **"+escape(c["subject"])+"** as your subject. Fill the other fields in the app or replace the placeholders yourself.","",
           "**Check the result**","",escape(c["check"]),""]
    if "look" in c:
        look=c["look"]
        lines+=["## Starting settings",""," · ".join(look[k] for k in ("ratio","grade","camera","transition")),""]
    if c["example"]=="custom":
        lines+=["Media by "+escape(c["mediaCredit"])+" · "+c["mediaLicense"],""]
    else:
        lines+=["The linked clip illustrates the technique. Adapt the prompt to your own footage.",""]
    return lines


def compile_catalog(check=False, media=False):
    expected={}
    def emit(file,lines):
        expected[PROMPTS/file]=("\n".join(lines).rstrip()+"\n").encode()
    cards=load_json(RES/"Library.json")
    scripts=load_json(RES/"Examples.json")
    known={c["id"] for c in cards}
    require(len(cards)==len(known) and known==set(scripts),"Library and examples must agree")
    featured=[]
    for path in sorted((PROMPTS/"styles").glob("*.json")):
        item=validate(load_json(path),known)
        require(item["id"]==path.stem,"File name must match id")
        featured.append(enrich(item))
    require(featured and len(featured)==len({c["title"] for c in featured}),"Check duplicate titles")
    actual={p.name for p in (PROMPTS/"media").iterdir() if not p.name.startswith(".")}
    custom={path.name for c in featured if c["example"]=="custom" for path in files(c)}
    require(actual==custom,"Only linked posters and clips belong in Prompts/media")
    if media:
        for name in sorted(custom):
            inspect(PROMPTS/"media"/name)
    featured.sort(key=lambda x:(x["example"]!="custom",x["category"].casefold(),x["id"]))
    base=basics(cards,scripts)
    packaged={"version":1,"styles":featured,"library":base}
    manifest=json.dumps(packaged,ensure_ascii=False,indent=2,sort_keys=True)
    require(len(manifest.encode())<16_000_000,"Split an oversized catalog into a companion pack")
    emit("catalog.json",[manifest])
    by_category=defaultdict(list)
    archive=defaultdict(list)
    for c in featured:
        by_category[c["category"]].append(c)
        emit("edits/"+c["id"]+".md",entry(c))
    for c in cards:
        archive[c["category"]].append(c)
    readme=["# Community Prompts","",
            f"Browse **{len(featured)} editable prompts** and **{len(cards)} technique studies** for [Argon Studio](../README.md). Each prompt has a worked example and a silent preview.","",
            "[Contribute a prompt](CONTRIBUTING.md) · [Use the template](template.json) · [Browse all techniques](library/README.md) · [Machine-readable catalog](catalog.json)","",
            "Open a title for the full prompt. Select the thumbnail for its sample. In the Mac app, use **Library → Community Prompts** to browse a release or sync a public GitHub fork. Replace the fields, then send the draft to Create or the timeline editor for review.","",
            "A preview demonstrates a technique. Output depends on the supplied images, clips and model. These are editorial starting points. No prompt guarantees engagement.",""]
    lookup=["# Technique directory","","[← Community Prompts](../README.md)","",
            "Choose a category to see its example clips and copyable editing directions.",""]
    for name,items in archive.items():
        path="library/"+slug(name)+".md"
        lookup.append(f"- [{name}]({slug(name)}.md) · {len(items)}")
        lines=["[← Directory](README.md) · [Community Prompts](../README.md)","","# "+name,""]
        for c in items:
            demo=scripts[c["id"]]
            image,movie=files({"example":c["id"]})
            src="../../"+image.relative_to(ROOT).as_posix()
            clip="../../"+movie.relative_to(ROOT).as_posix()
            lines += ["## "+escape(c["title"]),"",f'[<img src="{src}" width="320" alt="Silent preview">]({clip})',"",
                      f'[Open silent preview]({clip}) · '+chr(96)+c["id"]+chr(96),"",escape(c["detail"]),"",
                      *fenced(c["prompt"]),"","**"+escape(demo["title"])+"**",""]
            lines += [f"{i}. {escape(v)}" for i,v in enumerate(demo["beats"],1)]+[""]
            if demo["fa"]:
                lines+=["<details><summary>Persian content example</summary>","",'<p dir="rtl">'+html.escape(demo["fa"])+"</p>","","</details>",""]
            if c["url"].startswith("https://"):
                lines+=["[Reference](<"+c["url"]+">)",""]
        emit(path,lines)
    emit("library/README.md",lookup)
    readme+=[" · ".join("["+escape(name)+"](#"+slug(name)+")" for name in by_category),""]
    for name,items in by_category.items():
        readme+=["## "+escape(name),"",*table(items,"../"),""]
    readme+=["## All technique studies",""," · ".join(f"[{name}](library/{slug(name)}.md)" for name in archive),"",
             "## Make it better","","Submit a focused example with one concrete check. Keep the work original, protect private information and send silent previews only. See [how to contribute](CONTRIBUTING.md)."]
    emit("README.md",readme)
    stale=[p for folder in ("edits","library") for p in (PROMPTS/folder).glob("*.md") if p not in expected]
    require(not stale, "Remove obsolete generated pages: "+", ".join(str(p.relative_to(ROOT)) for p in stale))
    for file,data in expected.items():
        require(not file.is_symlink() and file.resolve().is_relative_to(PROMPTS.resolve()),"Unsafe target")
        if check:
            require(file.exists() and file.read_bytes()==data,"Run python3 Tools/community.py to update "+str(file.relative_to(ROOT)))
        else:
            file.parent.mkdir(exist_ok=True,parents=True)
            file.write_bytes(data)
    print(f"{len(featured)} prompts · {len(base)} library studies · {len(expected)} generated files · checks passed")

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--check",action="store_true",help="fail on stale generated files")
    cli.add_argument("--media",action="store_true",help="verify and decode custom media using FFprobe and FFmpeg")
    args=cli.parse_args()
    compile_catalog(args.check,args.media)
