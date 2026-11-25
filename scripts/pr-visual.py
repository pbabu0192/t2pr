#!/usr/bin/env python3
"""Build a browser page (a) or a CodeTour (b) for a PR from steps.json, then open it.

usage: pr-visual.py <steps.json> [a|b|none]

steps.json: {"repo": "owner/name", "number": 1, "head": "<headRefOid>", "title": "...",
  "gist": "...", "why": "why the PR exists, from the ticket", "example": "...", "diagram": "...",
  "flow": "the core logic as a call tree; 2 spaces per level; end a line with [N] to link step N; ignored when there are stories",
  "stories": [{"title": "...", "need": "...", "obvious": "the simple way", "blocked": "why it fails",
               "so": [{"phase": "build|run|ci|...", "text": "one hop", "ref": "path:line", "step": N}],
               "cost": "..."}],
  "steps": [{"title": "...", "file": "path", "line": 10, "end": 20, "note": "...",
             "kind": "core|other (default core; other = tests, docs, config: shown folded at the end)",
             "explain": [{"line": 12, "note": "what this line does and why"}],
             "before": "...", "after": "...",
             "why": [{"text": "...", "tag": "stated|inferred", "source": "PR body|ticket|commit|thread"}],
             "why_not": [{"text": "alternative and why not used", "tag": "...", "source": "..."}],
             "tests": "what proves this step",
             "hunks": ["text in the hunks to show"], "show": [start, end]}],
  "threads": [{"summary": "...", "state": "resolved|open"}],
  "not_tested": "...", "extra": "decisions, tests, watch for; one point per line",
  "learn": {"concepts": [{"name": "...", "explain": "...", "use": "how this PR uses it", "source": "URL",
                          "story": {same shape as a stories item, hops without step}}],
            "design": "boundaries, data flow, trade-offs, alternatives, failure modes; one point per line",
            "core": [{"title": "...", "file": "path", "hunks": [...] or "show": [start, end],
                      "notes": [{"line": 12, "note": "what this line does"}]}],
            "quiz": [{"q": "question", "a": "answer"}]}}
"learn" (level 2) adds a Learn tab: every concept needs a source, quiz has 3 to 5 questions.
All fields except repo, number, head, title, gist and steps[].title/file/line/note are optional.
A step shows its file's diff hunks (all, or those containing a "hunks" string), or with "show"
the unchanged lines start..end at the PR head. A hop's "step" (1-based) folds that step's code into
the hop; a step belongs to at most one hop, the rest stay under Core changes. Fails if the PR head moved since "head".
Output lands next to steps.json; "none" writes the page without opening it.
"""
import html, json, pathlib, re, shutil, subprocess, sys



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
    if s.get("why"):
        parts.append(f"<p><b>Why.</b></p>{reasons(s['why'], f'step {i + 1} why')}")
    if s.get("why_not"):
        parts.append(f"<p><b>Why not.</b></p>{reasons(s['why_not'], f'step {i + 1} why_not')}")
    if s.get("tests"):
        parts.append(f"<p><b>Tests.</b> {inline(s['tests'])}</p>")
    return "".join(parts)


STORY_ROWS = (("need", "Need"), ("obvious", "Obvious way"), ("blocked", "Blocked"))


def story_html(st, where, code_for=None):
    st.get("so") or fail(f"{where}: a story needs 'so' hops")
    rows = "".join(f"<div class=\"srow {k}\"><span class=slab>{label}</span><p>{inline(st[k])}</p></div>"
                   for k, label in STORY_ROWS if st.get(k))
    hops = []
    for h in st["so"]:
        ref = f"<span class=sref>{inline(h['ref'])}</span>" if h.get("ref") else ""
        phase = f"<span class=sphase>{html.escape(h['phase'])}</span>" if h.get("phase") else ""
        row = f"{phase}<span class=stext>{inline(h['text'])}</span>{ref}"
        k = h.get("step")
        if k and code_for:
            hops.append(f"<li class=hasc><details class=\"step hop\" id=s{k - 1}><summary>{row}</summary>"
                        f"<div class=hbody>{code_for(k)}</div></details>")
        else:
            hops.append(f"<li>{row}")
    cost = (f"<div class=\"srow cost\"><span class=slab>Cost</span><p>{inline(st['cost'])}</p></div>"
            if st.get("cost") else "")
    head_ = f"<h3>{html.escape(st['title'])}</h3>" if st.get("title") else ""
    return (f"<div class=story>{head_}{rows}<div class=\"srow so\"><span class=slab>So</span>"
            f"<ol class=hops>{''.join(hops)}</ol></div>{cost}</div>")


def flow_html(text):
    rows = []
    for line in text.splitlines():
        if not line.strip():
            continue
        depth = (len(line) - len(line.lstrip())) // 2
        label, link = line.strip(), ""
        m = re.search(r"\s*\[(\d+)\]\s*$", label)
        if m:
            k = int(m.group(1))
            1 <= k <= len(steps) or fail(f"flow links step {k}, but there are {len(steps)} steps")
            label = label[:m.start()]
            link = f" <a class=chip href=#s{k - 1} onclick=\"openStep({k - 1})\">step {k}</a>"
        rows.append(f"<li style=\"--d:{depth}\"><code>{html.escape(label)}</code>{link}")
    return f"<ul class=flow>{''.join(rows)}</ul>"


threads = spec.get("threads", [])
why_pr = spec.get("why", "").strip()
learn = spec.get("learn")


def code_rows(s):
    """(kind, old, new, text) rows: kind is add, del, ctx or hunk; old/new are line numbers or None."""
    if "show" in s:
        start, end = s["show"]
        text = content(s["file"]).splitlines()
        start <= min(end, len(text)) or fail(f"{s['file']} has no lines {start}..{end} at {head[:7]}")
        return [("ctx", i, i, text[i - 1]) for i in range(start, min(end, len(text)) + 1)]
    rows = []
    for hunk in re.split(r"(?m)^(?=@@ )", step_diff(s)[1]):
        m = re.match(r"@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@ ?(.*)", hunk)
        if not m:
            continue
        old, new = int(m.group(1)), int(m.group(2))
        rows.append(("hunk", None, None, m.group(3)))
        for line in hunk.split("\n")[1:]:
            if line.startswith("\\") or line == "":
                continue
            mark, body = line[0], line[1:]
            if mark == "+":
                rows.append(("add", None, new, body)); new += 1
            elif mark == "-":
                rows.append(("del", old, None, body)); old += 1
            else:
                rows.append(("ctx", old, new, body)); old += 1; new += 1
    return rows


def fold_context(rows, keep, edge=2):
    """Fold runs of more than 2*edge+1 unchanged lines; head lines in keep stay."""
    out, run = [], []
    def flush():
        if len(run) > 2 * edge + 1 and not any(r[2] in keep for r in run[edge:-edge]):
            out.extend(run[:edge] + [("skip", None, None, len(run) - 2 * edge)] + run[-edge:])
        else:
            out.extend(run)
        run.clear()
    for r in rows:
        if r[0] == "ctx":
            run.append(r)
        else:
            flush(); out.append(r)
    flush()
    return out


def split_rows(rows):
    """Pair each block of removed lines with the added lines after it: (kind, left, right) per table row."""
    out, dels, adds = [], [], []
    def flush():
        for i in range(max(len(dels), len(adds))):
            out.append(("chg", dels[i] if i < len(dels) else None, adds[i] if i < len(adds) else None))
        dels.clear(); adds.clear()
    for r in rows:
        if r[0] == "del":
            if adds:
                flush()
            dels.append(r)
        elif r[0] == "add":
            adds.append(r)
        else:
            flush(); out.append((r[0], r, r))
    flush()
    return out


def code_html(s, notes, where):
    """The code split old | new; rows stay aligned when lines wrap; each note sits under its line."""
    for n in notes:
        isinstance(n.get("line"), int) and n.get("note") or fail(f"{where}: each explain needs a line number and a note")
    by_line, shown = {}, set()
    for k, n in enumerate(notes, 1):
        by_line.setdefault(n["line"], []).append((k, n["note"]))
    url = f"https://github.com/{repo}/blob/{head}/{s['file']}"
    rows = code_rows(s) if "show" in s else fold_context(code_rows(s), set(by_line))
    cell = lambda r, side, cls: (f"<td class=\"no {cls}\">{r[1 if side == 'l' else 2]}</td><td class=\"c {cls}\"><code>{html.escape(r[3]) or ' '}</code></td>"
                                 if r else "<td class=\"no none\"></td><td class=\"c none\"></td>")
    one = "show" in s
    span = 2 if one else 4
    body = []
    for kind, left, right in split_rows(rows):
        if kind == "skip":
            body.append(f"<tr class=gap><td colspan={span}>⋯ {left[3]} unchanged lines</td></tr>")
            continue
        if kind == "hunk":
            body.append(f"<tr class=gap><td colspan={span}>⋯ {html.escape(left[3])}</td></tr>")
            continue
        if kind == "ctx":
            body.append(f"<tr>{'' if one else cell(left, 'l', 'ctx')}{cell(right, 'r', 'ctx')}</tr>")
        else:
            body.append(f"<tr>{cell(left, 'l', 'del')}{cell(right, 'r', 'add')}</tr>")
        no = right[2] if right else None
        if no in by_line and no not in shown:
            shown.add(no)
            body += [f"<tr class=nrow><td colspan={span}><div class=lnote><span class=nb>{k}</span>{inline(note)}</div></td></tr>"
                     for k, note in by_line[no]]
    rest = [(k, n) for k, n in enumerate(notes, 1) if n["line"] not in shown]
    body += [f"<tr class=nrow><td colspan={span}><div class=lnote><span class=nb>{k}</span><a class=ln href=\"{html.escape(url)}#L{n['line']}\">"
             f"L{n['line']}</a> {inline(n['note'])}</div></td></tr>" for k, n in rest]
    cols = "<col class=nw><col>" * (span // 2)
    return (f"<div class=code><div class=cfile><a href=\"{html.escape(url)}\">{html.escape(s['file'])}</a></div>"
            f"<table><colgroup>{cols}</colgroup>{''.join(body)}</table></div>")


def learn_html():
    if not learn:
        return ""
    concepts, core, quiz = learn.get("concepts", []), learn.get("core", []), learn.get("quiz", [])
    for c in concepts:
        c.get("source") or fail(f"learn concept {c.get('name', '?')!r} needs a primary source")
    3 <= len(quiz) <= 5 or fail(f"learn quiz needs 3 to 5 questions, not {len(quiz)}")
    parts = ["<h3>Concepts</h3>"] if concepts else []
    for c in concepts:
        parts.append(f"<p><b>{html.escape(c['name'])}.</b> {inline(c.get('explain', ''))}"
                     f"{'<br><i>In this PR:</i> ' + inline(c['use']) if c.get('use') else ''}"
                     f" <a class=src href=\"{html.escape(c['source'])}\">source</a></p>")
        if c.get("story"):
            parts.append(story_html(c["story"], f"concept {c['name']!r} story"))
    design = [re.sub(r"^\s*-\s+", "", l).strip() for l in learn.get("design", "").splitlines() if l.strip()]
    if design:
        parts.append("<h3>Design</h3><ul>" + "".join(f"<li>{inline(d)}" for d in design) + "</ul>")
    if core:
        parts.append("<h3>Core change, line by line</h3>")
    for i, c in enumerate(core):
        parts.append(f"<details class=card id=c{i} open><summary><b>{html.escape(c.get('title', c['file']))}</b></summary>"
                     f"{code_html(c, c.get('notes', []), f'learn core {i + 1}')}</details>")
    parts.append("<h3>Check yourself</h3><p>Write your answer as a note on a question. "
                 "The builder checks it here.</p><ol>")
    for q in quiz:
        parts.append(f"<li class=quiz><p>{inline(q['q'])}</p>"
                     f"<details class=ans><summary>Show answer</summary><p>{inline(q['a'])}</p></details>")
    parts.append("</ol>")
    return "".join(parts)


def before_after(s):
    if not (s.get("before") or s.get("after")):
        return ""
    return (f"<p class=ba><span class=before>{inline(s.get('before', ''))}</span> → "
            f"<span class=after>{inline(s.get('after', ''))}</span></p>")


def step_url(s):
    return f"https://github.com/{repo}/blob/{head}/{s['file']}#L{s['line']}" + (f"-L{s['end']}" if "end" in s else "")


def step_body(s, i):
    return (f"<p class=note>{inline(s['note'])}</p>{before_after(s)}"
            f"{code_html(s, s.get('explain', []), f'step {i + 1}')}"
            f"<div class=meta>{step_parts(s, i)}</div>"
            f"<p class=ask>💬 Ask about this step: select any code or text above and add a note.</p>")


def step_card(s, i):
    kind = s.get("kind", "core")
    kind in ("core", "other") or fail(f"step {i + 1}: kind must be core or other, not {kind!r}")
    return (f"<details class=\"card step\" id=s{i}{' open' if kind == 'core' else ''}>"
            f"<summary><span class=num>{i + 1}</span><b>{html.escape(s['title'])}</b>"
            f"<a class=loc href=\"{html.escape(step_url(s))}\">{html.escape(s['file'])}:{s['line']}</a></summary>"
            f"{step_body(s, i)}</details>")


def build_page():
    owner = {}
    for n, st in enumerate(spec.get("stories", []), 1):
        for k in (h["step"] for h in st.get("so", []) if "step" in h):
            isinstance(k, int) and 1 <= k <= len(steps) or fail(f"story {n} links step {k}, but there are {len(steps)} steps")
            k not in owner or fail(f"step {k} is in two hops (story {owner[k]} and story {n})")
            owner[k] = n
    hop_code = lambda k: step_body(steps[k - 1], k - 1)
    stories = "".join(story_html(st, f"story {n}", hop_code) for n, st in enumerate(spec.get("stories", []), 1))
    core = [(i, s) for i, s in enumerate(steps) if i + 1 not in owner and s.get("kind", "core") == "core"]
    other = [(i, s) for i, s in enumerate(steps) if i + 1 not in owner and s.get("kind", "core") != "core"]
    core_html = "".join(step_card(s, i) for i, s in core)
    other_html = "".join(step_card(s, i) for i, s in other)
    flow = "" if spec.get("stories") else spec.get("flow", "").rstrip()  # stories already give the chain
    toc = "".join(f"<li><a href=#s{i} onclick=\"openStep({i})\">{html.escape(s['title'])}</a>"
                  for i, s in core + other)
    learn_part = learn_html()
    wrap = []
    if threads:
        wrap.append("<h3>Review threads</h3><ul>" + "".join(
            f'<li>{inline(t["summary"])} <span class=state>{html.escape(t.get("state", ""))}</span>' for t in threads) + "</ul>")
    if not_tested:
        wrap.append(f"<h3>Not tested</h3><p>{inline(not_tested)}</p>")
    if extra:
        wrap.append("<h3>Watch for</h3><ul>" + "".join(f"<li>{inline(e)}" for e in extra) + "</ul>")
    return f"""<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>PR #{number} {html.escape(title)}</title>
<style>
:root{{--bg:#fff;--fg:#1f2328;--muted:#656d76;--line:#d0d7de;--card:#fff;--soft:#f6f8fa;--accent:#0969da;
  --accent-soft:#ddf4ff;--ok:#1a7f37;--bad:#cf222e;--warn-soft:#fff8c5;--ok-soft:#dafbe1;--del-soft:#ffebe9}}
@media (prefers-color-scheme:dark){{:root{{--bg:#0d1117;--fg:#e6edf3;--muted:#8d96a0;--line:#30363d;--card:#161b22;
  --soft:#1c2128;--accent:#4493f8;--accent-soft:#121d2f;--ok:#3fb950;--bad:#f85149;--warn-soft:#3b2e0a;--ok-soft:#12261e;--del-soft:#2d1517}}}}
*{{box-sizing:border-box}}
body{{background:var(--bg);color:var(--fg);font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
  max-width:1180px;margin:0 auto;padding:2rem 1rem 4rem}}
a{{color:var(--accent);text-decoration:none}} a:hover{{text-decoration:underline}}
code{{font:12.5px ui-monospace,SFMono-Regular,Menlo,monospace;background:var(--soft);padding:.1em .35em;border-radius:4px}}
pre{{background:var(--soft);border:1px solid var(--line);border-radius:8px;padding:.9rem;overflow:auto;font-size:12.5px}}
h1{{font-size:1.5rem;margin:.2rem 0}} h2{{font-size:1.15rem;margin:2rem 0 .6rem}} h3{{font-size:1rem;margin:1.4rem 0 .4rem}}
h4{{font-size:.8rem;text-transform:uppercase;letter-spacing:.04em;color:var(--muted);margin:1rem 0 .4rem}}
.top{{display:flex;gap:.6rem;align-items:center;color:var(--muted);font:12px ui-monospace,monospace}}
.pill{{border:1px solid var(--line);border-radius:999px;padding:.05rem .6rem}}
.hero{{border-left:4px solid var(--accent);background:var(--accent-soft);border-radius:8px;padding:.9rem 1.1rem;margin:1rem 0}}
.hero p{{margin:.3rem 0}}
.banner{{border:1px dashed var(--line);border-radius:8px;padding:.5rem .9rem;color:var(--muted);font-size:13.5px}}
.card{{background:var(--card);border:1px solid var(--line);border-radius:10px;margin:.8rem 0;padding:.2rem 1rem .6rem}}
.card>summary{{cursor:pointer;list-style:none;display:flex;gap:.6rem;align-items:center;padding:.6rem 0}}
.card>summary::-webkit-details-marker{{display:none}}
.num{{flex:none;width:1.7rem;height:1.7rem;border-radius:50%;background:var(--accent);color:#fff;
  display:grid;place-items:center;font-size:13px;font-weight:600}}
.loc{{margin-left:auto;color:var(--muted);font:12px ui-monospace,monospace}}
.note{{margin:.2rem 0 .8rem}}
.ba{{font-size:14px}} .before{{color:var(--bad)}} .after{{color:var(--ok)}}
.ln{{font:12px ui-monospace,monospace}}
.meta{{font-size:14px}} .meta ul{{margin:.2rem 0 .6rem}}
.ask{{color:var(--muted);font-size:13px;margin:.8rem 0 0}}
.flow{{list-style:none;padding:.6rem 1rem;margin:0;background:var(--soft);border:1px solid var(--line);border-radius:8px}}
.flow li{{padding:.15rem 0 .15rem calc(var(--d) * 1.4rem);position:relative}}
.flow li code{{background:none;padding:0}}
.chip{{font-size:12px;background:var(--accent-soft);border-radius:999px;padding:.05rem .55rem;margin-left:.4rem}}
.toc{{columns:2;font-size:14px;color:var(--muted)}}
.tag{{font-size:11px;padding:0 .4em;border-radius:3px}} .stated{{background:var(--ok-soft)}} .inferred{{background:var(--warn-soft)}}
.src,.state{{color:var(--muted);font-size:12px}}
.other>summary{{cursor:pointer;color:var(--muted);font-weight:600;padding:.4rem 0}}
.tabs{{display:flex;gap:.4rem;margin:1rem 0}}
.tabs button{{font:inherit;padding:.35rem 1.1rem;border:1px solid var(--line);border-radius:999px;background:var(--card);color:var(--fg);cursor:pointer}}
.tabs button[aria-selected=true]{{background:var(--accent);color:#fff;border-color:var(--accent)}}
.ans{{border:none;padding:0}} .quiz{{margin:.8em 0}}
.code{{border:1px solid var(--line);border-radius:8px;overflow:hidden;margin:.7rem 0;
  font:11.5px/1.55 ui-monospace,SFMono-Regular,Menlo,monospace;background:var(--card)}}
.cfile{{padding:.35rem .8rem;background:var(--soft);border-bottom:1px solid var(--line);font-weight:600}}
.code table{{width:100%;border-collapse:collapse;table-layout:fixed}}
.code col.nw{{width:3.4em}}
.code td{{padding:0;vertical-align:top}}
.code td.no{{color:var(--muted);text-align:right;padding-right:.6em;user-select:none;opacity:.8}}
.code td.c code{{display:block;font:inherit;background:none;padding:0 .7em 0 .3em;border-radius:0;white-space:pre-wrap;
  word-break:break-word;padding-left:calc(.3em + 2ch);text-indent:-2ch}}
.code td.c+td.no{{border-left:1px solid var(--line)}}
.code .add{{background:var(--ok-soft)}} .code .del{{background:var(--del-soft)}} .code .none{{background:var(--soft)}}
.code tr.gap td{{padding:.2rem .8rem;color:var(--muted);background:var(--soft);font-style:italic;
  border-top:1px solid var(--line);border-bottom:1px solid var(--line)}}
.code tr.nrow td{{padding:0}}
.lnote{{margin:.3rem .8rem .5rem 3.6em;padding:.4rem .7rem;border-left:3px solid var(--accent);background:var(--accent-soft);
  border-radius:6px;font:14px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;display:flex;gap:.55rem;align-items:baseline}}
.nb{{flex:none;font:700 11px ui-monospace,monospace;color:#fff;background:var(--accent);border-radius:999px;
  min-width:1.4em;text-align:center;padding:.05rem .3rem}}
@media (max-width:700px){{.lnote{{margin-left:.6rem}}}}
.story{{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:.4rem 1rem .8rem;margin:.9rem 0}}
.hops li.hasc{{display:block;padding:0}}
.hop>summary{{cursor:pointer;list-style:none;display:flex;flex-wrap:wrap;gap:.5rem;align-items:center;padding:.45rem .7rem}}
.hop>summary::-webkit-details-marker{{display:none}} .hop>summary::before{{font-size:14px}}
.hbody{{border-top:1px solid var(--line);padding:.4rem .9rem .8rem}}
.step>summary::before{{content:"▸";color:var(--accent);font-size:18px;flex:none;width:1rem}} .step[open]>summary::before{{content:"▾"}}
.codeall{{float:right;font:inherit;font-size:13px;padding:.25rem .8rem;border:1px solid var(--line);border-radius:999px;
  background:var(--card);color:var(--fg);cursor:pointer}}
.story h3{{margin:.5rem 0 .6rem}}
.srow{{display:grid;grid-template-columns:6.2rem 1fr;gap:.7rem;align-items:start;padding:.45rem .6rem;
  border-left:4px solid var(--line);border-radius:6px;margin:.35rem 0}}
.srow p{{margin:0}} .srow>*{{min-width:0}}
.slab{{font-size:10.5px;font-weight:700;text-transform:uppercase;letter-spacing:.05em;padding-top:.25rem}}
.need{{border-color:var(--accent);background:var(--accent-soft)}}
.obvious{{border-color:var(--muted);background:var(--soft)}}
.blocked{{border-color:var(--bad);background:color-mix(in srgb,var(--bad) 10%,transparent)}} .blocked .slab{{color:var(--bad)}}
.so{{border-color:var(--ok);background:var(--ok-soft)}} .so .slab{{color:var(--ok)}}
.cost{{border-color:#bf8700;background:var(--warn-soft)}}
.hops{{list-style:none;margin:0;padding:0}}
.hops li{{display:flex;flex-wrap:wrap;gap:.5rem;align-items:center;background:var(--card);border:1px solid var(--line);
  border-radius:8px;padding:.45rem .7rem;position:relative}}
.hops li+li{{margin-top:1.4rem}}
.hops li+li::before{{content:"↓";position:absolute;top:-1.35rem;left:1.2rem;color:var(--ok);font-weight:700}}
.sphase{{font:11px ui-monospace,monospace;background:var(--accent-soft);color:var(--accent);border-radius:999px;padding:.05rem .55rem}}
.stext{{flex:1;min-width:12rem}}
.sref{{font:12px ui-monospace,monospace;color:var(--muted)}}
@media (max-width:700px){{.toc{{columns:1}} .loc{{display:none}} .srow{{grid-template-columns:1fr}}}}
</style>
<div class=top><span class=pill>{html.escape(repo)}#{number}</span><span>head {head[:7]}</span></div>
<h1>{html.escape(title)}</h1>
{'<nav class=tabs><button data-tab=walk aria-selected=true>Walkthrough</button><button data-tab=learn aria-selected=false>Learn</button></nav>' if learn_part else ''}
<section id=walk>
<div class=hero><p><b>Gist.</b> {inline(spec['gist'])}</p>
{f'<p><b>Why.</b> {inline(why_pr)}</p>' if why_pr else ''}
{f'<p><b>Example.</b><br>{lines_html(example)}</p>' if example else ''}</div>
<p class=banner>💬 Ask anything: select code or text on this page and add a note. The answer appears here.</p>
{f'<h2>Flow</h2>{flow_html(flow)}' if flow else ''}
{f'<h2>Diagram</h2><pre>{html.escape(diagram)}</pre>' if diagram else ''}
{f'<h2>Stories<button class=codeall type=button>Expand all code</button></h2>{stories}' if stories else ''}
{f'<h2>Core changes</h2><ol class=toc>{toc}</ol>' if core else ''}
{core_html}
{f'<details class=other><summary>Other changes ({len(other)}): tests, docs, config</summary>{other_html}</details>' if other else ''}
{''.join(wrap)}
</section>
{f'<section id=learn><h2>Learn</h2>{learn_part}</section>' if learn_part else ''}
<script>
const openStep = i => {{ for (let d = document.getElementById('s' + i); d; d = d.parentElement.closest('details')) d.open = true; }};
const codeAll = document.querySelector('.codeall');
codeAll && codeAll.addEventListener('click', () => {{
  const open = codeAll.textContent.startsWith('Expand');
  document.querySelectorAll('#walk details.step').forEach(d => d.open = open);
  codeAll.textContent = open ? 'Collapse all code' : 'Expand all code';
}});
// Tabs: without script both sections stay visible, one under the other.
const tabs = document.querySelectorAll('.tabs button');
const show = name => {{
  tabs.forEach(b => b.setAttribute('aria-selected', b.dataset.tab === name));
  ['walk', 'learn'].forEach(id => {{ const s = document.getElementById(id); if (s) s.hidden = id !== name; }});
}};
tabs.forEach(b => b.addEventListener('click', () => show(b.dataset.tab)));
if (tabs.length) show(location.hash === '#learn' ? 'learn' : 'walk');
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
        if s.get("explain"):
            desc += "\n\n**What the code does.**\n" + "\n".join(f"- L{n['line']}: {n['note']}" for n in s["explain"])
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
