# Watching a PR

Once a PR exists, create a schedule yourself with a 5-minute interval: "watch PR <url> for new
comments and failed checks until it's merged or closed; check comments from both reviewers and
Copilot." An agent can't start a self-paced `/every`; the user may type one instead. Stop the
schedule once the PR is merged or closed.

Set `next_action` in `status.yaml` to "Watching PR <url>; restart the watch on resume". A schedule
dies with its session, so Resume must restart it.

Handle each new comment yourself by default; escalate and wait only when it's ambiguous, conflicts
with an approved decision, or needs a product/business call — that should be the rare exception,
not the default.

- **Conversational** (a question, a nit, a clarification): reply in the casual teammate tone from
  Handoff and resolve the thread right away (`gh api graphql` with the `resolveReviewThread`
  mutation; `gh` has no native resolve command).
- **Code change requested**: make the edit in the worktree and tell the user what changed and why —
  never commit or push it, the user still does that. Keep that thread open and recheck it on each
  later wake; resolve it only once the worktree has no uncommitted changes for that file and the
  local branch is no longer ahead of its upstream, confirming the fix is actually pushed, not just
  made.

This requires the session to stay running and `--experimental` enabled (both are set by
`kickoff`); the schedule stops firing if the session closes.
