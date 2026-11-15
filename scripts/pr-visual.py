#!/usr/bin/env python3
"""Build a browser page (a) or a CodeTour (b) for a PR from steps.json, then open it.

usage: pr-visual.py <steps.json> [a|b|none]

steps.json: {"repo": "owner/name", "number": 1, "head": "<headRefOid>", "title": "...",
  "gist": "...", "why": "why the PR exists, from the ticket", "example": "...", "diagram": "...",
  "steps": [{"title": "...", "file": "path", "line": 10, "end": 20, "note": "...",
             "before": "...", "after": "...",
             "why": [{"text": "...", "tag": "stated|inferred", "source": "PR body|ticket|commit|thread"}],
             "why_not": [{"text": "alternative and why not used", "tag": "...", "source": "..."}],
             "tests": "what proves this step",
             "hunks": ["text in the hunks to show"], "show": [start, end]}],
  "threads": [{"summary": "...", "state": "resolved|open"}],
  "not_tested": "...", "extra": "decisions, tests, watch for; one point per line"}
All fields except repo, number, head, title, gist and steps[].title/file/line/note are optional.
A step shows its file's diff hunks (all, or those containing a "hunks" string), or with "show"
the unchanged lines start..end at the PR head. Fails if the PR head moved since "head".
Output lands next to steps.json; "none" writes the page without opening it.
"""
import html, json, pathlib, re, shutil, subprocess, sys

D2H = "https://cdn.jsdelivr.net/npm/diff2html@3.4.56/bundles"
CSS_SRI = "sha384-PdRCG/+r1waybtXfuDB9Kmv2h7AGoN6WaTZ5OF+ctPeR9BGne0FaKRQnUeGV4nDL"
JS_SRI = "sha384-WV/85F8QlW9zrU6tCec7YGnPJWFExGkFiGU9Ir/5QHjLhu1jcvhe8XoVdWsCLZ7b"


def gh(*args):
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout


def fail(msg):
    sys.exit(f"pr-visual: {msg}")


spec_path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else fail(__doc__.split("\n\n")[1])
mode = sys.argv[2] if len(sys.argv) > 2 else "a"
mode in ("a", "b", "none") or fail(f"mode must be a, b or none, not {mode}")
out = spec_path.parent
spec = json.loads(spec_path.read_text())
repo, number, head = spec["repo"], str(spec["number"]), spec["head"]

now = gh("pr", "view", number, "-R", repo, "--json", "headRefOid", "-q", ".headRefOid").strip()
now == head or fail(f"PR head moved from {head[:7]} to {now[:7]}; gather again and update steps.json")
diff = gh("pr", "diff", number, "-R", repo)
files = {}
for chunk in re.split(r"(?m)^(?=diff --git )", diff):
    m = re.match(r"diff --git a/\S+ b/(\S+)", chunk)
    if m:
        files[m.group(1)] = chunk

contents = {}


def content(path):
    if path not in contents:
        try:
            contents[path] = gh("api", "-H", "Accept: application/vnd.github.raw",
                                f"repos/{repo}/contents/{path}?ref={head}")
        except subprocess.CalledProcessError:
            contents[path] = ""  # deleted at head; the step's diff still shows the change
    return contents[path]


def step_diff(s):
    path = s["file"]
    path in files or fail(f"{path} is not in the PR diff; use \"show\" for unchanged code")
    header, *hunks = re.split(r"(?m)^(?=@@ )", files[path])
    needles = s.get("hunks")
    picked = [h for h in hunks if not needles or any(n in h for n in needles)]
    picked or fail(f"no hunk in {path} contains any of {needles}")
    return header, "".join(picked)


def numbered(path, start, end):
    text = content(path).splitlines()
    end = min(end, len(text))
    start <= end or fail(f"{path} has no lines {start}..{end} at {head[:7]}")
    return "\n".join(f"{i:>5}  {text[i - 1]}" for i in range(start, end + 1))


def inline(text):
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(text))


steps = spec["steps"]
steps or fail("steps is empty")
diagram = spec.get("diagram", "").rstrip()
example = spec.get("example", "").strip()
not_tested = spec.get("not_tested", "")
extra = [re.sub(r"^\s*-\s+", "", line).strip() for line in spec.get("extra", "").splitlines() if line.strip()]
title = spec["title"]


def lines_html(text):
    return "<br>".join(inline(line) for line in text.splitlines())


def reasons(items, where):
    out = []
    for r in items:
        tag = r.get("tag", "")
        tag in ("stated", "inferred") or fail(f"{where}: tag must be stated or inferred, not {tag!r}")
        src = f" <span class=src>{html.escape(r['source'])}</span>" if r.get("source") else ""
        out.append(f"<li>{inline(r['text'])} <span class=\"tag {tag}\">{tag}</span>{src}")
    return "<ul>" + "".join(out) + "</ul>" if out else ""


def step_parts(s, i):
    parts = []
    if s.get("before") or s.get("after"):
        parts.append(f"<p class=ba><span class=before>{inline(s.get('before', ''))}</span> → "
                     f"<span class=after>{inline(s.get('after', ''))}</span></p>")
    if s.get("why"):
        parts.append(f"<p><b>Why.</b></p>{reasons(s['why'], f'step {i + 1} why')}")
    if s.get("why_not"):
        parts.append(f"<p><b>Why not.</b></p>{reasons(s['why_not'], f'step {i + 1} why_not')}")
    if s.get("tests"):
        parts.append(f"<p><b>Tests.</b> {inline(s['tests'])}</p>")
    return "".join(parts)


threads = spec.get("threads", [])
why_pr = spec.get("why", "").strip()


def build_page():
    blocks, toc = [], []
    for i, s in enumerate(steps):
        if "show" in s:
            visual = f"<pre class=code>{html.escape(numbered(s['file'], *s['show']))}</pre>"
        else:
            # The plain diff stays visible if diff2html cannot load, e.g. offline.
            visual = f"<div class=d2h><pre>{html.escape(''.join(step_diff(s)))}</pre></div>"
        url = f"https://github.com/{repo}/blob/{head}/{s['file']}#L{s['line']}" + (f"-L{s['end']}" if "end" in s else "")
        blocks.append(f"<details id=s{i}{' open' if i == 0 else ''}><summary><b>{i + 1}. {html.escape(s['title'])}</b>"
                      f"<a class=loc href=\"{html.escape(url)}\">{html.escape(s['file'])}:{s['line']}</a></summary>"
                      f"<p>{inline(s['note'])}</p>{step_parts(s, i)}{visual}</details>")
        toc.append(f"<li><a href=#s{i} onclick=\"document.getElementById('s{i}').open=true\">{html.escape(s['title'])}</a>")
    return f"""<!doctype html><meta charset=utf-8><title>PR #{number} {html.escape(title)}</title>
<link rel=stylesheet href="{D2H}/css/diff2html.min.css" integrity="{CSS_SRI}" crossorigin=anonymous>
<style>body{{font:14px -apple-system,sans-serif;max-width:1200px;margin:2em auto;padding:0 1em}}
details{{border:1px solid #ddd;border-radius:6px;margin:.6em 0;padding:.4em .8em}}
summary{{cursor:pointer}} .loc{{color:#888;font:12px monospace;margin-left:1em}}
.rev{{color:#888;font:12px monospace}} pre{{background:#f6f8fa;padding:.8em;overflow:auto;font-size:12px}}
.tag{{font-size:11px;padding:0 .4em;border-radius:3px}} .stated{{background:#dafbe1}} .inferred{{background:#fff8c5}}
.src,.state{{color:#888;font-size:12px}} .before{{color:#a40e26}} .after{{color:#116329}}</style>
<h2>{html.escape(repo)}#{number} {html.escape(title)}</h2>
<p class=rev>head {head[:7]}</p>
<p><b>Gist.</b> {inline(spec['gist'])}</p>
{f'<p><b>Why.</b> {inline(why_pr)}</p>' if why_pr else ''}
{f'<p><b>Example.</b><br>{lines_html(example)}</p>' if example else ''}
{f'<pre>{html.escape(diagram)}</pre>' if diagram else ''}
<ol>{''.join(toc)}</ol>
{''.join(blocks)}
{'<p><b>Review threads.</b></p><ul>' + ''.join(f'<li>{inline(t["summary"])} <span class=state>{html.escape(t.get("state", ""))}</span>' for t in threads) + '</ul>' if threads else ''}
{f'<p><b>Not tested.</b> {inline(not_tested)}</p>' if not_tested else ''}
{'<ul>' + ''.join(f'<li>{inline(e)}' for e in extra) + '</ul>' if extra else ''}
<script src="{D2H}/js/diff2html-ui-slim.min.js" integrity="{JS_SRI}" crossorigin=anonymous></script>
<script>
const draw = el => {{
  if (el.dataset.done || typeof Diff2HtmlUI === 'undefined') return; el.dataset.done = 1;
  new Diff2HtmlUI(el, el.textContent, {{outputFormat: 'side-by-side', drawFileList: false, matching: 'lines'}}).draw();
}};
document.querySelectorAll('details').forEach(d => {{
  const go = () => d.open && d.querySelectorAll('.d2h').forEach(draw);
  d.addEventListener('toggle', go); go();
}});
</script>
"""


def build_tour():
    # Each step embeds the head file so no checkout is needed.
    overview = f"**Gist.** {spec['gist']}" + (f"\n\n**Example.**\n\n{example}" if example else "") \
        + (f"\n\n```text\n{diagram}\n```" if diagram else "")
    virtual = dict(file="OVERVIEW.md", contents=f"PR #{number}: {title} @ {head[:7]}\n")
    tour = [dict(title="Overview", description=overview, **virtual)]
    for i, s in enumerate(steps):
        desc = s["note"]
        for label, key in (("Why", "why"), ("Why not", "why_not")):
            if s.get(key):
                desc += f"\n\n**{label}.**\n" + "\n".join(
                    f"- {r['text']} _({r.get('tag', '')}{', ' + r['source'] if r.get('source') else ''})_" for r in s[key])
        if "show" not in s:
            desc += f"\n\n```diff\n{step_diff(s)[1]}```"
        lines = content(s["file"]).count("\n") + 1
        step = dict(title=f"{i + 1}. {s['title']}", file=s["file"], contents=content(s["file"]),
                    line=min(s.get("end", s["line"]), lines), description=desc)
        if "end" in s:
            step["selection"] = {"start": {"line": s["line"], "character": 1},
                                 "end": {"line": min(s["end"], lines), "character": 200}}
        tour.append(step)
    wrap = [f"**Not tested.** {not_tested}"] if not_tested else []
    wrap += [f"- {e}" for e in extra]
    if wrap:
        tour.append(dict(title="Wrap-up", description="\n\n".join(wrap), **virtual))
    return {"$schema": "https://aka.ms/codetour-schema", "title": f"PR #{number} {title}", "steps": tour}


if mode == "b":
    (out / ".tours").mkdir(exist_ok=True)
    tour_path = out / ".tours/pr.tour"
    tour_path.write_text(json.dumps(build_tour(), indent=2))
    print(f"wrote {tour_path}")
    subprocess.run(["code", "-n", str(out)], check=True)
    print("In VS Code: CodeTour panel in Explorer, press play on the tour.")
else:
    page_path = out / "explain.html"
    page_path.write_text(build_page())
    print(f"wrote {page_path}")
    if mode == "a":
        subprocess.run([shutil.which("open") or "xdg-open", str(page_path)], check=True)
