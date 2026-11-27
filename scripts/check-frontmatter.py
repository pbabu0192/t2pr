#!/usr/bin/env python3
"""Fail on skill or agent frontmatter that a YAML loader rejects or misreads.

Usage: check-frontmatter.py FILE...

Standard library only, so it accepts a strict subset of YAML: one `key: value` per line, where
the value is double-quoted, single-quoted, a block scalar (`|` or `>` with indented lines), or a
plain scalar with no `: ` or ` #` inside and no YAML indicator at its start. Anything else fails
with the file, line and reason, even when some YAML parser would accept it.
"""
import re
import sys

KEY = re.compile(r"^([A-Za-z][A-Za-z0-9_-]*):(?: (.*))?$")
INDICATORS = "-?:,[]{}#&*!|>'\"%@`"


def plain_error(v):
    if v[0] in INDICATORS:
        return f"plain value starts with '{v[0]}'; quote it"
    if ": " in v or v.endswith(":"):
        return "plain value has ': ' (YAML reads it as a mapping); quote it"
    if " #" in v:
        return "plain value has ' #' (YAML reads the rest as a comment); quote it"
    return None


def value_error(v):
    if v.startswith('"'):
        body = v[1:-1] if len(v) > 1 and v.endswith('"') else None
        if body is None or re.search(r'(?<!\\)"', body):
            return "bad double-quoted value"
        if re.search(r'\\(?![0abtnvfre "/\\N_LPxuU])', body):
            return "bad escape in double-quoted value"
        return None
    if v.startswith("'"):
        body = v[1:-1] if len(v) > 1 and v.endswith("'") else None
        if body is None or "'" in body.replace("''", ""):
            return "bad single-quoted value"
        return None
    return plain_error(v)


def check(path):
    lines = open(path, encoding="utf-8").read().split("\n")
    if not lines or lines[0] != "---":
        return [f"{path}:1: no frontmatter (first line must be ---)"]
    try:
        end = lines.index("---", 1)
    except ValueError:
        return [f"{path}:1: frontmatter has no closing ---"]
    errors, seen, block = [], set(), False
    for n, line in enumerate(lines[1:end], start=2):
        if block and (line.startswith(" ") or not line):
            continue
        block = False
        m = KEY.match(line)
        if not m:
            errors.append(f"{path}:{n}: not a 'key: value' line")
            continue
        key, v = m.group(1), (m.group(2) or "").strip()
        if key in seen:
            errors.append(f"{path}:{n}: duplicate key '{key}'")
        seen.add(key)
        if re.fullmatch(r"[|>][+-]?", v):
            block = True
            continue
        err = value_error(v) if v else None
        if err:
            errors.append(f"{path}:{n}: {key}: {err}")
    for key in ("name", "description"):
        if key not in seen:
            errors.append(f"{path}: missing '{key}'")
    return errors


def main(paths):
    errors = [e for p in paths for e in check(p)]
    for e in errors:
        print(e, file=sys.stderr)
    return 1 if errors or not paths else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
