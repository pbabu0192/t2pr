"""Helpers for scripts/feedback.sh: the client-data gate and the decision file.

  feedback.py words <data root>              print the client words, one per line
  feedback.py check <data root> < text       exit 1 and print the first client word found
  feedback.py decision <json> <out dir>      validate the checker's decision; write title, body,
                                             reason and fix to <out dir>; print
                                             "<kind>\t<verdict>\t<duplicate_of or 0>\t<type>"

Client words: registered repo names and folder names, the tracker site, project key and
GitHub tracker repo, ticket keys seen in tasks/, the data folder name, and the lines of
feedback/blocklist.txt. A ticket key is blocked as a key (WHU) and as KEY-123.
Placeholders from the issue templates (PROJ-123, example-service) stay allowed.
"""
import json
import os
import re
import sys

ALLOWED = {"proj", "example-service", "t2pr", "feedback", "tasks", "knowledge"}
KEY = re.compile(r"^([A-Z][A-Z0-9]{1,9})-\d+$")


def registry_words(path):
    words, keys = set(), set()
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError:
        return words, keys
    section = ""
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip())
        m = re.match(r"\s*([^:#]+):\s*(.*?)\s*$", line)
        if not m:
            continue
        name, value = m.group(1).strip().strip("\"'"), m.group(2).strip().strip("\"'")
        if indent == 0:
            section = name
            if name == "repos_root" and value:
                words.add(os.path.basename(value.rstrip("/")))
            continue
        if section == "repositories" and indent == 2:
            words.add(name)
        if name == "path" and value:
            words.add(os.path.basename(value.rstrip("/")))
        if section == "tracker" and name == "site" and value:
            words.add(value)
            words.add(value.split(".")[0])
        if section == "tracker" and name == "project" and value:
            keys.add(value.upper())
        if section == "tracker" and name == "repo" and value:
            words.add(value)
            words.update(value.split("/"))
    return words, keys


def client_words(root):
    words, keys = registry_words(os.path.join(root, "repositories.local.yaml"))
    words.add(os.path.basename(os.path.abspath(root)))
    try:
        for name in os.listdir(os.path.join(root, "tasks")):
            m = KEY.match(name)
            if m:
                keys.add(m.group(1))
    except OSError:
        pass
    try:
        for line in open(os.path.join(root, "feedback", "blocklist.txt"), encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                words.add(line)
    except OSError:
        pass
    words = {w for w in words if len(w) >= 3 and w.lower() not in ALLOWED}
    keys = {k for k in keys if k.lower() not in ALLOWED}
    return sorted(words), sorted(keys)


def first_hit(text, words, keys):
    for k in keys:
        m = re.search(r"(?<![A-Za-z0-9])" + re.escape(k) + r"(?![A-Za-z0-9])", text)
        if m:
            return m.group(0)
    for w in words:
        m = re.search(r"(?<![\w.-])" + re.escape(w) + r"(?![\w-]|\.\w)", text, re.IGNORECASE)
        if m:
            return m.group(0)
    return None


def decision(path, out):
    """Validate the decision file. Any problem → message on stderr, exit 1."""
    try:
        d = json.load(open(path, encoding="utf-8"))
    except (OSError, ValueError) as e:
        print("decision file missing or not JSON: %s" % e, file=sys.stderr)
        return 1
    if not isinstance(d, dict):
        print("decision is not an object", file=sys.stderr)
        return 1
    kind, verdict = d.get("kind"), d.get("verdict")
    if kind not in ("engine", "data"):
        print("kind must be engine or data", file=sys.stderr)
        return 1
    if verdict not in ("real", "not-supported", "unclear"):
        print("verdict must be real, not-supported or unclear", file=sys.stderr)
        return 1
    dup = d.get("duplicate_of") or 0
    if isinstance(dup, str) and dup.lstrip("#").isdigit():
        dup = int(dup.lstrip("#"))
    if not isinstance(dup, int) or isinstance(dup, bool) or dup < 0:
        print("duplicate_of must be an issue number or null", file=sys.stderr)
        return 1
    typ = d.get("type") if d.get("type") in ("bug", "feature", "miss", "other") else "other"
    texts = {k: d.get(k) or "" for k in ("title", "body", "reason", "data_fix")}
    if any(not isinstance(v, str) for v in texts.values()):
        print("title, body, reason and data_fix must be text", file=sys.stderr)
        return 1
    texts["title"] = " ".join(texts["title"].split())[:100]
    if kind == "engine" and verdict == "real" and (not texts["title"] or not texts["body"].strip()):
        print("a real engine item needs a title and a body", file=sys.stderr)
        return 1
    if kind == "data" and verdict == "real" and not texts["data_fix"].strip():
        print("a real data item needs data_fix", file=sys.stderr)
        return 1
    ev = d.get("evidence") or []
    if isinstance(ev, str):
        ev = [ev]
    texts["evidence"] = "; ".join(str(e) for e in ev)
    for k, v in texts.items():
        with open(os.path.join(out, k), "w", encoding="utf-8") as f:
            f.write(v.replace("\r", ""))
    print("%s\t%s\t%d\t%s" % (kind, verdict, dup, typ))
    return 0


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "decision":
        return decision(sys.argv[2], sys.argv[3])
    if len(sys.argv) != 3 or sys.argv[1] not in ("words", "check"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    words, keys = client_words(sys.argv[2])
    if sys.argv[1] == "words":
        print("\n".join(keys + words))
        return 0
    hit = first_hit(sys.stdin.read(), words, keys)
    if hit:
        print(hit)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
