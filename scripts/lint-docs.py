#!/usr/bin/env python3
"""Doc lint, run by check.sh: lint-docs.py <engine root>.

1. Every "<N>-step lifecycle" / "<N> phases" in README, GLOSSARY and WORKFLOW names the number of
   numbered steps under "## Ticket lifecycle" in ticket-workflow/SKILL.md (the authority).
2. Every Markdown table outside code fences has as many header cells as separator cells
   (GitHub does not render the table otherwise).
Prints one line per problem and exits 1, or exits 0 silently.
"""
import pathlib
import re
import sys

WORDS = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen".split()
COUNT = re.compile(r"\b(\d+|[A-Za-z]+)[- ](?:step lifecycle|phases)\b", re.I)
SEPARATOR = re.compile(r"^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$")


def cells(line):
    line = line.strip()
    line = line[1:] if line.startswith("|") else line
    line = line[:-1] if line.endswith("|") and not line.endswith("\\|") else line
    return len(re.split(r"(?<!\\)\|", line))


def main(root):
    root = pathlib.Path(root)
    problems = []

    skill = (root / ".github/skills/ticket-workflow/SKILL.md").read_text().splitlines()
    on, steps = False, 0
    for line in skill:
        if line.startswith("## "):
            on = line.startswith("## Ticket lifecycle")
        elif on and re.match(r"\d+\. \*\*", line):
            steps += 1
    for name in ("README.md", "GLOSSARY.md", "WORKFLOW.md"):
        path = root / name
        if not path.exists():
            continue
        for n, line in enumerate(path.read_text().splitlines(), 1):
            for m in COUNT.finditer(line):
                word = m.group(1).lower()
                value = int(word) if word.isdigit() else WORDS.index(word) if word in WORDS else None
                if value is not None and value != steps:
                    problems.append(f"{name}:{n}: says {m.group(0)!r}; SKILL.md lifecycle has {steps} steps")

    skip = {".git", "node_modules", ".claude"}
    for path in sorted(root.rglob("*.md")):
        if skip & set(path.relative_to(root).parts):
            continue
        lines = path.read_text(errors="replace").splitlines()
        fence = False
        for i, line in enumerate(lines):
            if line.lstrip().startswith(("```", "~~~")):
                fence = not fence
                continue
            if fence or "|" not in line or i + 1 >= len(lines) or not SEPARATOR.match(lines[i + 1]):
                continue
            if "|" not in lines[i + 1]:
                continue  # a setext heading underline, not a table
            head, sep = cells(line), cells(lines[i + 1])
            if head != sep:
                rel = path.relative_to(root)
                problems.append(f"{rel}:{i + 1}: table header has {head} cells, separator {sep}")

    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
