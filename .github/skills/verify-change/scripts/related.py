"""Resolve the related repos for a repo from related-repos.yml (no third-party YAML library needed).

    related.py status <config> <repo-root>
        RELATED_STATUS=no-config | unconfigured | none | configured
    related.py resolve <config> <repo-root> <clone-dir>
        One RELATED=name|role|abs-path|branch@sha|notes line per related repo. A repo with no local
        path is shallow-cloned from `url`, else `remote`, into <clone-dir>/<name>.

Parses only the subset the example file uses: groups -> repos -> scalar keys, plus `related: []`.
"""
import os
import re
import subprocess
import sys


def parse(path):
    groups, group, repo = [], None, None
    for raw in open(path, encoding="utf-8"):
        line = raw.split(" #", 1)[0].rstrip() if not raw.lstrip().startswith("#") else ""
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip())
        m = re.match(r"\s*(-\s+)?([A-Za-z_]+):\s*(.*)$", line)
        if not m:
            continue
        item, key, value = m.group(1), m.group(2), m.group(3).strip().strip("'\"")
        if item and key == "name" and (group is None or indent <= group["indent"]):
            group = {"indent": indent, "name": value, "repos": []}
            groups.append(group)
            repo = None
        elif item and group is not None:
            repo = {key: value}
            group["repos"].append(repo)
        elif repo is not None and indent > group["indent"]:
            repo[key] = value
    return groups


def norm_remote(url):
    url = url.strip().lower()
    url = re.sub(r"^(https?|ssh|git)://", "", url)
    url = re.sub(r"^[^@/]+@", "", url)
    url = url.replace(":", "/", 1) if ":" in url.split("/", 1)[0] else url
    return re.sub(r"\.git/?$", "", url).rstrip("/")


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def find_group(groups, repo_root):
    remote = norm_remote(git("-C", repo_root, "remote", "get-url", "origin") or "")
    real = os.path.realpath(repo_root)
    for g in groups:
        for r in g["repos"]:
            for key in ("remote", "url"):
                if remote and r.get(key) and norm_remote(r[key]) == remote:
                    return g, r
            if r.get("path") and os.path.realpath(os.path.expanduser(r["path"])) == real:
                return g, r
    return None, None


def main():
    cmd, config, repo_root = sys.argv[1], sys.argv[2], sys.argv[3]
    if not os.path.isfile(config):
        print("RELATED_STATUS=no-config")
        return
    group, me = find_group(parse(config), repo_root)
    others = [r for r in group["repos"] if r is not me] if group else []
    if cmd == "status":
        state = "unconfigured" if group is None else ("none" if not others or me.get("related") == "[]" else "configured")
        print(f"RELATED_STATUS={state}")
        return
    clone_dir = sys.argv[4]
    for r in others:
        name, role, notes = r.get("name", "?"), r.get("role", "other"), r.get("notes", "")
        path = os.path.expanduser(r["path"]) if r.get("path") else ""
        if not (path and os.path.isdir(path)):
            src = r.get("url") or r.get("remote")
            path = os.path.join(clone_dir, name)
            try:
                ok = bool(src) and subprocess.run(["git", "clone", "--quiet", "--depth", "1", src, path],
                                                  capture_output=True, timeout=120).returncode == 0
            except subprocess.TimeoutExpired:
                ok = False
            if not ok:
                print(f"RELATED={name}|{role}|unavailable|clone failed: {src or 'no path, url or remote'}|{notes}")
                continue
        rev = f"{git('-C', path, 'rev-parse', '--abbrev-ref', 'HEAD')}@{git('-C', path, 'rev-parse', '--short', 'HEAD')}"
        print(f"RELATED={name}|{role}|{os.path.realpath(path)}|{rev}|{notes}")


main()
