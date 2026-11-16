---
name: feedback-to-ticket
description: Checks one t2pr feedback note and writes a decision file. Run only by scripts/feedback.sh.
---

# Feedback to ticket

You did not see the session that wrote the note. Judge it from the note and the code only. You
write one file: the decision JSON at the path in the prompt. You cannot post anything; the script
does that after its own client-data check.

## Steps

1. Read the note. Read its `Evidence` paths when they exist.
2. **Kind.** `engine`: t2pr itself (anything under `scripts/`, `templates/`, `.github/` in the
   engine, the `t2pr`, `kickoff` or `prsum` commands). `data`: the data repo's own content
   (knowledge pages, `INDEX.md`, its `AGENTS.md`, `verify-change/` configs, custom skills there).
3. **Verdict.** Check the claim against the code. Cite `path:line` for what you read.
   - `real`: the code shows the problem or the gap, or the request is new and fits t2pr.
   - `not-supported`: the code shows the claim is wrong, or it already works as asked.
   - `unclear`: the note is too vague to check. Say what is missing in `reason`.
4. **Duplicate.** Read the open issues file. If one covers the same problem, set `duplicate_of`
   and write `body` as a short comment that adds only what is new.
5. **Write** (engine + real): a self-contained issue in the shape of
   `.github/ISSUE_TEMPLATE/bug.md` (bug, miss) or `feature.md` (feature, other). Plain words, one
   fact per line, `[assumption]` on what you did not see in code.
   **No client data**: no word from the client-words list, no internal ticket keys or text, no
   hostnames, repo names or people. Use placeholders: `PROJ-123`, `example-service`.
6. **Data + real**: write `data_fix`: the file, the line to change, and the new line.

## Decision file

```json
{
  "kind": "engine | data",
  "verdict": "real | not-supported | unclear",
  "type": "bug | feature | miss | other",
  "reason": "one line",
  "evidence": ["scripts/t2pr:120"],
  "duplicate_of": null,
  "title": "short issue title (engine + real)",
  "body": "issue body or comment (engine + real)",
  "data_fix": "file, old line, new line (data + real)"
}
```

Write valid JSON only, then stop. Do not edit any other file.
