#!/usr/bin/env python3
"""t2pr drift: report knowledge-page lines whose cited source no longer matches the code.

Read-only: it never writes a file and never runs a command from a page.
usage: drift.py <data root> [page ...]        (t2pr drift runs it through drift.sh)

A source is `path:N`, `path:LN`, `path:N-M` or `path:LN-LM` where path has a `/` or a file
extension. Sources inside URLs, code fences or `<placeholders>` are ignored. The repo is the
registered repo named on the same line, else the only registered repo that has the file.
Backtick snippets in the line (not paths, not URLs, at least 4 characters) are looked for near the
cited line: any one found within 3 lines → still true; found elsewhere in the file → moved (nearest
occurrence); not in the file → changed. A line with no snippet is only checked for file and line.
Snippets match whole dotted tokens: `orders.created` does not match `orders.created.v2`, and so
`user` does not match `user.name` either. Put the full dotted name in the backticks.
"""
import os
import re
import sys

DIRS = ("knowledge", "technologies", "external", "epics", "repos")
URL = re.compile(r"[A-Za-z][A-Za-z0-9+.-]*://\S+")
SRC = re.compile(
    r"(?<![\w/.:<\\-])((?:[\w.-]+/)+[\w.-]+|[\w.-]+\.[A-Za-z][A-Za-z0-9]*):L?(\d+)(?:-L?(\d+))?(?![\w/\\])")
TICK = re.compile(r"`([^`]+)`")
WINDOW = 3


def clean(text, width=80):
    text = "".join(c if c.isprintable() else " " for c in text).strip()
    return text if len(text) <= width else text[: width - 1] + "…"


def registry(data_root):
    """Minimal line parser for repositories.local.yaml (block style, as the shell scripts read it)."""
    path = os.path.join(data_root, "repositories.local.yaml")
    if not os.path.isfile(path):
        return None, {}
    repos_root, repos, current, in_repos = "", {}, None, False
    for raw in open(path, encoding="utf-8", errors="replace"):
        line = raw.split(" #")[0].rstrip()
        if not line.strip():
            continue
        if not line.startswith(" "):
            in_repos = line.startswith("repositories:")
            if line.startswith("repos_root:"):
                repos_root = line.split(":", 1)[1].strip().strip("\"'")
            continue
        if in_repos and re.match(r"^  [^ ]", line) and line.rstrip().endswith(":"):
            current = line.strip()[:-1]
        elif in_repos and current and line.strip().startswith("path:"):
            repos[current] = line.split(":", 1)[1].strip().strip("\"'")
    root = os.path.expanduser(repos_root)
    resolved = {}
    for name, p in repos.items():
        p = os.path.expanduser(p)
        resolved[name] = p if os.path.isabs(p) else os.path.join(root, p)
    return path, resolved


def read_lines(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", errors="replace").splitlines()


def snippets(line, src_texts):
    out = []
    for s in TICK.findall(line):
        s = s.strip()
        if len(s) < 4 or "<" in s or "://" in s or SRC.search(s) or "/" in s:
            continue
        if any(s in t or t in s for t in src_texts):
            continue
        out.append(s)
    return out


def has(text, s):
    """s occurs in text as a whole token: orders.created does not match orders.created.v2."""
    left = r"(?<!\w)(?<!\w[.-])" if re.match(r"\w", s[0]) else ""
    right = r"(?!\w|[.-]\w)" if re.match(r"\w", s[-1]) else ""
    return re.search(left + re.escape(s) + right, text) is not None


_LISTINGS = {}


def exists_exact(repo_dir, rel):
    """The path exists with exactly this case (macOS file systems ignore case)."""
    cur = repo_dir
    for part in os.path.normpath(rel).split(os.sep):
        if part in ("", "."):
            continue
        if cur not in _LISTINGS:
            try:
                _LISTINGS[cur] = set(os.listdir(cur))
            except OSError:
                _LISTINGS[cur] = set()
        if part not in _LISTINGS[cur]:
            return False
        cur = os.path.join(cur, part)
    return True


def safe_file(repo_dir, rel):
    if os.path.isabs(rel) or ".." in rel.split("/"):
        return None
    full = os.path.realpath(os.path.join(repo_dir, rel))
    base = os.path.realpath(repo_dir)
    return full if full.startswith(base + os.sep) else None


def check(repo_dir, rel, n, end, snips):
    full = safe_file(repo_dir, rel)
    if full is None:
        return "?", "unsafe path (absolute or ..): not checked"
    if not os.path.isfile(full) or not exists_exact(repo_dir, rel):
        return "✗", "file gone"
    lines = read_lines(full)
    last = max(n, end or n)
    if n < 1 or last > len(lines):
        return "✗", f"line {last} past end (file has {len(lines)} lines)"
    if not snips:
        return "=", ""
    lo, hi = max(1, n - WINDOW), min(len(lines), last + WINDOW)
    if any(has(lines[i - 1], s) for s in snips for i in range(lo, hi + 1)):
        return "✓", ""
    hits = [i for i, text in enumerate(lines, 1) if any(has(text, s) for s in snips)]
    if hits:
        k = min(hits, key=lambda i: (abs(i - n), i))
        return "~", f"moved to line {k}"
    return "✗", f"not found; line {n} now: {clean(lines[n - 1])}"


def pages(data_root, args):
    if args:
        out = []
        base = os.path.realpath(data_root)
        for a in args:
            p = os.path.realpath(os.path.join(data_root, a))
            if not p.startswith(base + os.sep) or not os.path.isfile(p):
                print(f"❌ t2pr drift: not a page in the data repo: {a}", file=sys.stderr)
                sys.exit(2)
            out.append(p)
        return out
    out = []
    for d in DIRS:
        for top, _, files in os.walk(os.path.join(data_root, d)):
            out += [os.path.join(top, f) for f in sorted(files) if f.endswith(".md")]
    return sorted(out)


def main(argv):
    if len(argv) < 2 or not os.path.isdir(argv[1]):
        print("usage: drift.py <data root> [page ...]", file=sys.stderr)
        return 2
    data_root = argv[1]
    reg_path, repos = registry(data_root)
    if reg_path is None:
        print(f"❌ t2pr drift: no repositories.local.yaml in {data_root}; run t2pr doctor first")
        return 0
    missing = sorted(n for n, p in repos.items() if not os.path.isdir(p))
    present = {n: p for n, p in repos.items() if os.path.isdir(p)}
    report, totals = [], {"✗": 0, "~": 0, "✓": 0, "=": 0, "?": 0}
    for page in pages(data_root, argv[2:]):
        rows, counts, fence = [], {"✗": 0, "~": 0, "✓": 0, "=": 0, "?": 0}, False
        for no, raw in enumerate(read_lines(page), 1):
            if raw.lstrip().startswith("```"):
                fence = not fence
                continue
            if fence:
                continue
            line = URL.sub(" ", raw)
            found = [m for m in SRC.finditer(line)]
            if not found:
                continue
            src_texts = [m.group(0) for m in found]
            snips = snippets(line, src_texts)
            named = [n for n in present if re.search(r"(?<![\w-])" + re.escape(n) + r"(?![\w-])", raw)]
            fact = clean(raw.strip(" -|"), 60)
            for m in found:
                rel, n = m.group(1), int(m.group(2))
                end = int(m.group(3)) if m.group(3) else None
                if os.path.isabs(rel) or ".." in rel.split("/"):
                    counts["?"] += 1
                    rows.append(f"  ? line {no}: {fact} | {m.group(0)}\n     unsafe path (absolute or ..): not checked")
                    continue
                having = [r for r, p in present.items() if exists_exact(p, rel)]
                cands = [r for r in named if r in having] or having
                missing_named = [r for r in missing if re.search(r"(?<![\w-])" + re.escape(r) + r"(?![\w-])", raw)]
                if len(cands) > 1:
                    mark, note, where = "?", "ambiguous: " + ", ".join(sorted(cands)) + " (name the repo on the line)", ""
                elif not cands and missing_named:
                    mark, note, where = "?", f"repo {missing_named[0]} is not on this machine: not checked", ""
                elif not cands and named:
                    where = named[0]
                    mark, note = check(present[where], rel, n, end, snips)
                elif not cands and missing:
                    mark, note, where = "?", "not in any repo on this machine; it may be in " + ", ".join(missing), ""
                elif not cands:
                    mark, note, where = "✗", "file not found in any registered repo", ""
                else:
                    where = cands[0]
                    mark, note = check(present[where], rel, n, end, snips)
                counts[mark] += 1
                if mark in ("✗", "~", "?"):
                    rows.append(f"  {mark} line {no}: {fact} | {m.group(0)}{' (' + where + ')' if where else ''}"
                                + (f"\n     {note}" if note else ""))
        if sum(counts.values()):
            report.append((os.path.relpath(page, data_root), rows, counts))
            for k in totals:
                totals[k] += counts[k]
    sources = sum(totals.values())
    print(f"🔎 t2pr drift: {len(report)} pages with sources, {sources} sources")
    for name in missing:
        print(f"  ⚠️  repo {name} is not on this machine: its sources were not checked")
    if not report:
        print("  no cited sources (path:line) found in " + ", ".join(d + "/" for d in DIRS))
        return 0
    for name, rows, c in report:
        print(name)
        for r in rows:
            print(r)
        print(f"  ✓ {c['✓']} still true · {c['=']} exist, not compared (no `snippet` on the line)")
    checked = totals["✓"] + totals["✗"] + totals["~"]
    print()
    if totals["=" ]:
        print(f"ℹ️  {totals['=']} lines have no `snippet`, so only their file and line were checked:"
              " put the key value in backticks to compare it")
    if totals["?"] or missing:
        print(f"⚠️  {totals['?']} sources not checked (?)" + (f"; {len(missing)} repos not on this machine" if missing else ""))
    if totals["✗"] or totals["~"]:
        print("👉 Next: update the ✗ and ~ lines in those pages (and their (checked …) dates)")
    elif totals["?"] or totals["="] or missing:
        print(f"✅ no drift in the {checked} compared lines; see the unchecked ones above")
    else:
        print(f"🎉 No drift: all {checked} lines still true.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
