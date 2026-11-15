# Setup

Read this only when `prep` prints `ROOT_STATUS=unset`, `RELATED_STATUS=no-config`, or `RELATED_STATUS=unconfigured`.

## Working folder (`ROOT_STATUS=unset`)

Ask where verification runs should live. Every worktree, cloned related repo, report, and saved probe goes in this one folder, so the user can see and clean up disk use in one place. Suggest `~/verify-change`. It must be a new or empty folder; the skill marks it with `.verify-change-root` and only ever deletes things it created there. Then run `<wt> set-root <folder>`, which saves it in `<CONFIG>/settings.env` for every host and session (`prep` prints `CONFIG`). In a t2pr workbench this is not asked: runs go to the workbench's local `verify-change/runs/`. To change it later, run `set-root` again; runs in the old folder stay there until cleaned up.

## Related repos

`<CONFIG>/related-repos.yml` tells the verifier which other repos depend on a repo: dashboards, alerts, API or event consumers, contracts, infrastructure, shared libraries. Format and examples: `related-repos.example.yml`. Per repo: `name`, `role`, and at least one of `path` (local checkout), `url`, or `remote`; `notes` says where the relevant parts live.

- **`no-config`** (first run after install, or the user asks to configure): ask which repos they work in and, for each, which other repos consume its logs, metrics, APIs, events, or config. Write the file, show it, then continue.
- **`unconfigured`** (this repo isn't in any group): ask once, "Does this repo have related repos (dashboards, alerts, consumers)? Paths or git URLs." Add it to a group, or add it with `related: []` if the answer is none, so it is never asked again.

Fold this question into the step 3 question so the user answers everything in one round-trip.
