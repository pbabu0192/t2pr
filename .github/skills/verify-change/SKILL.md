---
name: verify-change
description: "Verify a change cold: fresh-context verifiers prove claims with runs and sweep breaking points. Use to verify, prove or review a PR, branch or diff, and before claiming work done."
---

# Verify Change

You are the **dispatcher**. You do not verify anything yourself. Hand a fresh-context verifier exactly what it needs and nothing that would bias it, then relay its verdict.

This session may already be long, and every turn here re-reads all of it. Keep to the calls below: `prep`, one question, `create`, the verifier(s) (+ the PR glimpse), `merge` (full) or `card` (quick), `finish`, one question, `remove`. Don't read the diff, the code, or the full report here. Exception: when fixing your own work (step 6), read the report's Defects and Missing companion changes sections: `sed -n '/^## Defects/,/^## Breaking/p;/^## Missing companion/,/^## Operability/p' <REPORT>`.

## The isolation rule

The verifier must judge the change cold. **Never pass it:** your reasoning, your plan, a summary of what you implemented, why you made a choice, or what you already tested. If you are the agent that wrote the change, this matters most: your explanation is the thing being checked.

**Pass only:** the target, the intent and instructions in the user's own words, paths, and the brief below.

A team knowledge index (shared lessons and rules, e.g. a workbench `INDEX.md`) is allowed: it predates the change and says nothing about it. Pass it only when the caller supplies one; ticket plans, decision logs and evidence notes stay out.

## Steps

`<wt>` below means `bash <skill-dir>/scripts/worktree.sh`.

### 1. Prep: one call

```bash
<wt> prep <repo-root> [PR number | PR URL | ref]
```

No argument: a dirty tree verifies the uncommitted change against `HEAD`, and a clean tree verifies `HEAD` against its merge-base with the default branch. It prints `TARGET`, `BASE`, `FILES`, `LINES_NON_TEST`, `RISKY_FILES`, a diff stat, any `WARN` (already merged, far behind), for a PR `PR_URL` and `GLIMPSE_SKILL` (step 5), `RELATED_STATUS`, and leftover runs for this repo. For a PR it fetches `pull/<n>/head` without touching the user's checkout. An error means there's nothing to verify: say so and stop.

**Instructions.** The user may add instructions after the target, e.g. `/verify-change 123 focus on the retry logic, skip acceptance tests, quick, opus`. Everything after the target is the instructions: keep them verbatim, from the user's message only. Mode, time limit, model or "where" named there answer that part of step 3; don't ask it again. The rest goes in the brief. Reuse the same instructions in every lane and every self-fix round.

`ROOT_STATUS=unset`, or `RELATED_STATUS=no-config` or `unconfigured`: read `SETUP.md` (first run). `manual` (no python3): read `related-repos.yml` yourself and build the `RELATED` lines for the brief.

### 2. Intent

Intent = what the change is **supposed** to do, from the person who asked for it. Sources in order:

1. The user's own words in this conversation that requested the change. Quote verbatim, never paraphrase.
2. A ticket or issue linked by the user, PR body, or commits (`gh issue view`, Jira/Linear connector if connected).
3. The PR description (`gh pr view <n> --json body`).

None states it → it becomes a question in step 3. Never use a commit message or your own summary as intent; that measures the change against itself.

### 3. Ask once: mode and time, model, where (+ intent, setup if needed)

Wall-clock time is the constraint, not tokens. Recommend a **mode** from `prep`'s output and the intent:
- **Quick (5 min):** one verifier. A narrow change by its intent; `LINES_NON_TEST` ≤ ~80; `FILES` ≤ 5; `RISKY_FILES=none`. Example: renaming or adding a field on an internal class.
- **Full (15 min):** three verifiers in parallel lanes (A claims, B breaking points, C approach). Anything else, or when unsure. A quick verifier returns `ESCALATE` within its first minutes if it finds a risky surface, e.g. that "internal" class is serialised to an API.

Ask **one** question (Claude Code: one `AskUserQuestion` call; elsewhere one plain-text message, then stop and wait), recommendation first in each part:

1. **Mode:** Quick (5 min) · Full (15 min, 3 parallel lanes). The user may name a different time limit.
2. **Model** for the verifier, small to large. Claude Code sub-agents take `haiku` · `sonnet` · `opus`; elsewhere, what the host's model picker offers, or ask for a name. Recommend mid-size for quick, strongest for full. A different model family from the one that wrote the change adds independence.
3. **Where:** **new sub-agents** (recommended, the user's default: fresh context, few turns here) · a separate session the user starts (only when the host can't run sub-agents, or can't use the chosen model for one; Copilot sets sub-agent models only in config; see `SEPARATE.md`).
4. Only when needed: the intent question ("What is this change meant to do? Any ticket link?") and the `SETUP.md` questions (working folder, related repos).

### 4. Create: one call

Quick: `<wt> create <repo-root> <TARGET> <BASE>`. Full: one run per lane, in the same shell call: `for l in A B C; do echo "## lane $l"; <wt> create <repo-root> <TARGET> <BASE>; done`.

Each prints `HEAD_WT`, `BASE_WT`, `REPORT`, `RUN_DIR`, and a `RELATED=name|role|path|branch@sha|notes` line per related repo, shallow-cloned if it has no local checkout. The worktrees are detached checkouts under the verify-change root; the user's checkout is never touched. Runs stay marked in use until `finish`, so no other session can delete them.

### 5. Dispatch the verifier(s)

Brief (fill the `<…>`, add nothing else). For full, one brief per lane with that lane's paths:

```
You are an independent verifier. You did not write this change and have no stake in it.
Read <skill-dir>/VERIFIER.md first and follow it exactly.

Mode: <quick|full>   Lane: <A|B|C, full only>   Time limit: <5|15|user's> min
Repo root (read-only for you): <repo-root>
Change worktree (you may write here): <HEAD_WT>
Base worktree (you may write here): <BASE_WT>
Target: <TARGET>   Base: <BASE>
Intent, verbatim from the requester:
"""
<intent>
"""
Ticket/spec: <link or pasted text, or "none">
Requester instructions, verbatim (apply as VERIFIER.md says):
"""
<instructions, or "none">
"""
Related repos (read-only): <the RELATED lines from create, or "none configured">
Knowledge index (read-only): <path supplied by the caller, or "none">
Write your report to: <REPORT>
Progress log (append as VERIFIER.md says): <PROGRESS>
Skill files: <skill-dir>/ (BREAKPOINTS.md, PROOFS.md, REPORT.md, hints/INDEX.md)
```

**New sub-agents:** pass the brief itself as the prompt. Full: dispatch all three lanes **in one message** so they run in parallel. Claude Code: `Agent` tool, `general-purpose`, `model: <chosen>`. Cursor, Copilot, Codex, Gemini: the host's sub-agent / task tool; if it can't run them in parallel, run the lanes one after another and say the time limit applied per lane. **Separate session:** follow `SEPARATE.md`. Neither possible: verify in this thread by following `VERIFIER.md` yourself (all lanes), and label the report **NOT INDEPENDENT**.

**PR glimpse (PR targets only, `prep` printed `PR_URL`):** in the same message as the verifier(s), dispatch one more sub-agent on a mid-size model (Claude Code: `sonnet`) with this prompt, and nothing about the verification:

```
Read <GLIMPSE_SKILL> and follow it at level 1 for <PR_URL>, read-only.
Output only: Gist (2 lines), Example (old vs new), Diagram (ASCII, ≤80 columns, boxes marked new/changed/unchanged).
Simplified Technical English: one idea per sentence, ≤20 words. Skip the other level 1 parts, the Visual question and the Close line.
<only the user's instructions about this summary, verbatim, if any>
```

`GLIMPSE_SKILL=none`: use the same prompt, with "Read the PR with `gh pr view` and `gh pr diff`" in place of the first line. Print its output to the user under `## PR at a glance` as soon as it returns, while the verifiers run. Never pass it, or anything from it, to a verifier.

**Progress:** right after dispatching, tell the user in one line that they can ask "status" anytime, or follow it live with `tail -f <PROGRESS>` (one per lane). When they ask, run `<wt> status <repo-root>` once and show its output as is. Don't poll on your own.

**Quick returned `ESCALATE: <reason>`:** tell the user in one line, release that run in the step 7 cleanup, and go straight to full (create three lane runs, dispatch) with the same model. Don't ask again.

### 6. Merge, relay the card

Full: `<wt> merge <reports-dir>/<lane A run name>-full.md <REPORT A> <REPORT B> <REPORT C>`. It writes one report whose verdict is the worst lane's (a missing lane report counts as GAPS, never VERIFIED) and prints the **card**. Quick: `<wt> card <REPORT>`.

The card is a fixed-shape summary built from the report files by a script. It opens with the verdict and a to-do count, then lists only what the user must act on: **FIX** (defects and missing companion changes, each with where and the fix; duplicates across lanes merged), **CHECK BY HAND** (deduplicated, top 5), **DECIDE** (false claims no defect explains, challenged decisions, approach doubts, out-of-scope side effects, conventions that differ from siblings, unneeded code; top 5). Then **COVERED**: one ✅/⚠️/❌/⚪ line per question (works, could break, approach, repo fit, side effects, extra code, other repos, supportable), and the report path. Print it **verbatim** as your reply, after the PR glimpse if there was one. Don't summarise, reorder, or add to it, and don't use the verifiers' returned text instead. Never soften a verdict, re-argue a finding, or mark something proven that a verifier did not. If the card can't be built (no python3), print the report's header lines and its Defects and Missing companion changes sections.

**If you invoked this on your own work before claiming done:** fix proven defects, then re-run `prep` (step 1) so the fixed code is what gets verified, skip the step 3 question (reuse mode, time, model and where), and continue with steps 4–6 and **new** verifiers (never the same ones, never with a note about what you fixed). At most two rounds; then report what remains. Only claim done on `VERIFIED`, or on `GAPS` after telling the user exactly which claims are unproven. Clean up all rounds together.

**If the user invoked it to review:** deliver the verdict and clean up. Fixing is a separate request.

### 7. Clean up: ask, then delete

```bash
<wt> finish <RUN_DIR>... (every lane, every round, any escalated quick run)
```

Releases the runs, then lists every run dir for this repo (this invocation's plus leftovers) with sizes, and reports or saved probes older than 14 days. In the same call, append `; sed -n '/^## Probes to adopt/,/^## /p' <REPORT or merged report>` to get the probe files worth keeping. Ask **one** question listing them all:

> Delete the verification worktrees? The report at `<REPORT>` is kept, and the verifier's probes are copied to `reports/<run>-probes/` before deletion.
> (Only if `finish` listed any) Also delete these reports and saved probes older than 14 days: `<list>`?
> Options: **Delete now** (recommended) · **Keep for now** (I'll ask again on the next run in this repo)

- **Delete now:** run `<wt> remove <path>...` yourself with the approved paths (worktrees, and old reports only if approved too), then confirm what was removed. Never hand the user a cleanup command to run. Never delete anything without the user's approval.
- **Keep:** leave them. The next `prep` in this repo lists them (and old reports), and the next cleanup asks again.
- No structured question tool: ask in plain text and stop; delete on the user's yes.
