# Verifier in a separate session

Read this only when the user chose a separate session, or the host can't run the verifier as a sub-agent with the chosen model.

1. Write the brief from SKILL.md step 5 to `<RUN_DIR>/brief.md`. Full mode: one brief per lane run, and one command per lane (three terminals) so the lanes still run in parallel.
2. Give the user one command to paste into a new terminal. It opens an interactive session in the change worktree with the chosen model, so tool approvals work as usual. Also add `--add-dir <RUN_DIR> --add-dir <directory of REPORT>`, and `--add-dir <path>` for each related repo (cloned ones live under `<RUN_DIR>/related`), so the session can write the base worktree and the report without approval prompts for every file.

| CLI | Command |
|---|---|
| Claude Code | `cd <HEAD_WT> && claude --model <model> --add-dir <skill-dir> --add-dir <repo-root> "$(cat <RUN_DIR>/brief.md)"` |
| Copilot | `cd <HEAD_WT> && copilot --model <model> --add-dir <skill-dir> --add-dir <repo-root> -i "$(cat <RUN_DIR>/brief.md)"` |
| Cursor, Gemini, Codex, other | open a new chat in `<HEAD_WT>`, pick the model, paste the contents of `<RUN_DIR>/brief.md` |

Include `Progress log: <PROGRESS>` in the brief as in SKILL.md, so `status` works for separate sessions too.

3. Wait for `<REPORT>` (every lane's, in full) without spending turns. Claude Code: a background shell `until [ -s <REPORT> ]; do sleep 30; done; sed -n 1,12p <REPORT>`, which notifies you when it lands. Other hosts: tell the user "Tell me when the verifier finishes," and stop.
4. Relay the card as in SKILL.md step 6 (`merge` for full, `card` for quick). Don't read the whole file into this session.

Cloud sessions can verify a pushed branch or PR only; they can't see local worktrees.
