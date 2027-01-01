"""Generate a searchable offline copy of the public feature checklist."""
import argparse
from collections import Counter
from html import escape as h
from pathlib import Path
import re

DOC = Path(__file__).resolve().parents[1] / "Documentation"
LABELS = ("Local", "Connected", "Partial", "Excluded")


def read():
    numbered = []
    for line in (DOC / "RequestedFeatures.txt").read_text(encoding="utf-8").splitlines():
        if line.startswith("- "):
            numbered.append(line[2:].split(" — ", 1))
    rows = []
    for line in (DOC / "Features.md").read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            group = line[3:]
        elif re.match(r"^\| \d+ ", line):
            n, name, state, detail = [x.strip() for x in line.split("|")[1:-1]]
            assert int(n) == len(rows) + 1 and state in LABELS and detail
            original, request = numbered[len(rows)]
            assert name == original, f"{n}. Expected {original}, received {name}"
            rows.append((group, n, name, state, detail, request))
    assert len(rows) == len(numbered) == 143
    return rows


def render(rows):
    counts = Counter(row[3] for row in rows)
    top = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="dark"><title>Argon Studio · Feature map</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#101216;color:#f3f4f7;font:16px/1.52 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
main{width:min(1120px,93%);margin:auto;padding:60px 0 120px}
small,label{font-size:12px;text-transform:uppercase;letter-spacing:.12em;font-weight:650;color:#8cebc6}
h1{font-size:clamp(34px,6vw,62px);line-height:1.14;letter-spacing:-.04em;margin:.3em 0}
p{color:#bec3cb;max-width:765px}h2{font-size:24px;letter-spacing:-.025em;margin:44px 0 13px}
header{padding:8px 0 10px;background:#101216fa;position:sticky;top:0;border-bottom:1px solid #353841;z-index:1}
nav,.search{display:flex;gap:7px;align-items:center;flex-wrap:wrap}nav{margin-top:10px}
input,select,button{border:1px solid #363a45;padding:9px 12px;border-radius:9px;font:inherit;color:inherit;background:#1a1d23}
input{flex:1;min-width:min(100%,250px)}select{max-width:100%}button{cursor:pointer;font-size:14px}
button[aria-pressed=true]{color:#081913;background:#93f2cd;border-color:#93f2cd}
output{margin-left:auto;color:#c3c6d2;font-size:14px}
article{background:#1a1d23;border:1px solid #2b2e37;padding:20px 23px;border-radius:14px;margin:9px 0;display:grid;grid-template-columns:34% 1fr;gap:22px}
article[hidden],section[hidden]{display:none}
article p{margin:0;color:#e1e4eb}b{display:block;font-size:17px}em{font-style:normal;font-weight:550;color:#969eae;font-variant-numeric:tabular-nums;margin-right:10px}
span{font-size:12px;letter-spacing:.03em;border-radius:6px;padding:3px 8px;display:inline-block;background:#2d353e;margin:7px 0 0}
.Local{color:#82e7bd;background:#17362b}.Connected{color:#9fc6ff;background:#1b304d}.Partial{color:#f5d584;background:#413315}.Excluded{color:#d2c3dc;background:#352c40}
summary{margin-top:7px;cursor:pointer;color:#a8adbb;font-size:13px}details{color:#a8adbb}footer{color:#acb3bf;margin:26px 0}
@media(max-width:700px){article{display:block;padding:16px}article p{margin-top:10px}main{padding-top:22px}header{position:static}button{padding:7px}output{margin:4px 0}select{width:100%}nav{gap:6px}}
@media print{header{display:none}article,article p,body{background:white;color:black}article{break-inside:avoid}h2{break-after:avoid}}
</style></head>
<body><main><small>Argon Studio &nbsp; / &nbsp; macOS &nbsp; / &nbsp; 0.2.0</small>
<h1>Feature map</h1>
<p>Explore 143 requested capabilities. Local tools can require a separate installation. Connected tools rely on an account, API or public data source. Partial entries describe what is still limited. The excluded feature reflects a change in the music workflow.</p>
<header><div class="search"><input type="search" id="q" aria-label="Search features" placeholder="Search features, workflows or tools…">
<select id="group" aria-label="Choose a section"><option value="">All sections</option>"""
    groups = list(dict.fromkeys(row[0] for row in rows))
    options = "".join(f"<option>{h(g)}</option>" for g in groups)
    buttons = '<button aria-pressed="true" data-filter="">All 143</button>'
    for state in LABELS:
        buttons += f'<button aria-pressed="false" data-filter="{state}">{state} {counts[state]}</button>'
    body = [top, options, "</select></div><nav>", buttons,
            '<output aria-live="polite">143 results</output></nav></header>']
    for group in groups:
        body.append(f'<section><h2>{h(group)}</h2>')
        for g, n, name, state, detail, request in rows:
            if g != group:
                continue
            body.append(f'<article data-state="{state}"><div><b><em>{int(n):02}</em>{h(name)}</b>'
                        f'<span class="{state}">{state}</span></div><div><p>{h(detail)}</p>'
                        f'<details><summary>Original request</summary>{h(request)}</details></div></article>')
        body.append("</section>")
    body.append("""<footer>Independent open-source project · Argon Studio</footer></main>
<script>
let active=''
const query=document.querySelector('#q'), group=document.querySelector('#group')
function filter(){
 let visible=0
 const search=query.value.toLocaleLowerCase().trim().split(/\\s+/)
 document.querySelectorAll('section').forEach(section=>{
  const label=section.querySelector('h2').textContent
  const before=visible
  for(const row of section.querySelectorAll('article')){
    const haystack=(label+' '+row.textContent).toLocaleLowerCase()
    row.hidden=Boolean((group.value&&label!==group.value)||(active&&row.dataset.state!==active)||!search.every(term=>haystack.includes(term)))
    if(!row.hidden)visible++
  }
  section.hidden=visible===before
 })
 document.querySelector('output').textContent=visible+(visible===1?' result':' results')
}
const buttons=document.querySelectorAll('button')
buttons.forEach(b=>b.addEventListener('click',()=>{
 active=b.dataset.filter
 buttons.forEach(a=>a.setAttribute('aria-pressed',a===b?'true':'false'))
 filter()
}))
query.addEventListener('input',filter)
group.addEventListener('change',filter)
filter()
</script></body></html>""")
    return "\n".join(body) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    items = read()
    html = render(items)
    target = DOC / "Feature-Status.html"
    if args.check:
        if not target.is_file() or target.read_text(encoding="utf-8") != html:
            raise SystemExit("Stale feature report. Run python3 Tools/features.py")
    else:
        target.write_text(html, encoding="utf-8")
    print(len(items), "entries verified", dict(Counter(row[3] for row in items)))
