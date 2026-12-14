#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# Tests run standalone (data root = this checkout), also when called from a new-mode install.sh.
unset T2PR_DATA_ROOT T2PR_ENGINE_ROOT 2>/dev/null || true
root=$(dirname "$script_dir")

required="
.github/agents/ticket-captain.agent.md
.github/skills/ticket-workflow/SKILL.md
.github/skills/ticket-workflow/RECON.md
.github/skills/ticket-workflow/SHAPING.md
.github/skills/ticket-workflow/EPIC.md
.github/skills/ticket-workflow/EXTERNAL.md
.github/skills/ticket-workflow/PR-WATCH.md
.github/skills/ticket-workflow/PLAN-BREAKER.md
.github/skills/ticket-workflow/DELIVERY.md
.github/skills/tracker/SKILL.md
.github/skills/tracker/JIRA.md
.github/skills/tracker/GITHUB.md
.github/skills/tracker/TICKET-TEMPLATE.md
.github/skills/tracker/scripts/setup-auth.sh
.github/skills/tracker/scripts/check-access.sh
.github/skills/pr-explain/SKILL.md
.github/skills/t2pr-feedback/SKILL.md
.github/skills/kickoff/SKILL.md
.github/skills/feedback-to-ticket/SKILL.md
scripts/feedback.py
scripts/models.sh
scripts/lint-docs.py
.github/skills/discover/SKILL.md
.github/skills/discover/HELPERS.md
templates/options-card.md
templates/discover-place.md
scripts/discover-check.sh
scripts/discover-facts.sh
scripts/test-discover.sh
templates/status.yaml
templates/intake.md
templates/evidence.md
templates/decisions.md
templates/plan.md
templates/handoff.md
templates/cross-repo-handoff.md
templates/learning.md
templates/proposal.md
templates/epic.md
scripts/init-task.sh
scripts/ticket-ref.sh
scripts/start-ticket.sh
scripts/register-repos.sh
scripts/install.sh
scripts/status.sh
scripts/learnings.sh
scripts/pr-explain.sh
scripts/pr-visual.py
scripts/pr-page.sh
scripts/deny.txt
scripts/deny-args.sh
scripts/guard.py
scripts/session-marker.sh
scripts/test-guard.sh
scripts/test-pr-page.sh
.github/skills/pr-explain/BUILDER.md
scripts/roots.sh
scripts/t2pr
scripts/test-modes.sh
scripts/guard-check.sh
scripts/test-delivery-skills.sh
scripts/test-install.sh
scripts/test-doctor.sh
scripts/doctor-fix.sh
scripts/drift.py
scripts/drift.sh
scripts/test-drift.sh
scripts/repo-add.sh
scripts/test-repo-add.sh
install.sh
.github/skills/start-work/SKILL.md
.github/skills/start-work/scripts/new-worktree.sh
.github/skills/finish-work/SKILL.md
.github/skills/finish-work/scripts/worktree-status.sh
.github/skills/finish-work/scripts/remove-worktree.sh
.github/skills/session-retro/SKILL.md
.github/skills/verify-change/SKILL.md
.github/skills/verify-change/VERIFIER.md
.github/skills/verify-change/scripts/worktree.sh
"

for path in $required; do
  [ -f "$root/$path" ] || { echo "missing: $path" >&2; exit 1; }
done

grep -q '^name: ticket-workflow$' "$root/.github/skills/ticket-workflow/SKILL.md" || {
  echo "bad skill name" >&2; exit 1;
}
grep -q '^description: .*Use when ' "$root/.github/skills/ticket-workflow/SKILL.md" || {
  echo "bad skill description" >&2; exit 1;
}
grep -q '^name: ticket-captain$' "$root/.github/agents/ticket-captain.agent.md" || {
  echo "bad agent name" >&2; exit 1;
}
grep -q '^description:' "$root/.github/agents/ticket-captain.agent.md" || {
  echo "missing agent description" >&2; exit 1;
}
grep -q '^name: tracker$' "$root/.github/skills/tracker/SKILL.md" || {
  echo "bad tracker skill name" >&2; exit 1;
}
grep -q '^name: pr-explain$' "$root/.github/skills/pr-explain/SKILL.md" || {
  echo "bad pr-explain skill name" >&2; exit 1;
}
grep -q '^name: discover$' "$root/.github/skills/discover/SKILL.md" || {
  echo "bad discover skill name" >&2; exit 1;
}
"$root/scripts/check-frontmatter.py" "$root"/.github/skills/*/SKILL.md "$root"/.github/agents/*.md || {
  echo "bad skill or agent frontmatter (see above)" >&2; exit 1;
}
"$root/scripts/test-frontmatter.sh" >/dev/null || { echo "frontmatter tests failed" >&2; exit 1; }
"$root/scripts/test-discover.sh" >/dev/null || { echo "discover tests failed" >&2; exit 1; }
[ ! -e "$root/skills/ticket-workflow/SKILL.md" ] || {
  echo "ticket-workflow must live in .github/skills" >&2; exit 1;
}
[ ! -e "$root/skills/tracker/SKILL.md" ] || {
  echo "tracker must live in .github/skills" >&2; exit 1;
}
if grep -q '{{WORKBENCH_PATH}}' "$root/.github/agents/ticket-captain.agent.md" \
  "$root/.github/skills/ticket-workflow/SKILL.md"; then
  echo "checkout paths must be provided at kickoff, not install time" >&2
  exit 1
fi
[ -z "$(grep -E 'COPILOT_(AGENT|SKILL)_DIR|\.copilot/(agents|skills)|WORKBENCH_PATH' "$root/scripts/install.sh" || true)" ] || {
  echo "install.sh must not install or rewrite agents and skills" >&2; exit 1;
}
for f in .github/skills/tracker/scripts/setup-auth.sh .github/skills/tracker/scripts/check-access.sh scripts/ticket-ref.sh scripts/discover-check.sh scripts/discover-facts.sh scripts/test-discover.sh scripts/pr-page.sh scripts/test-pr-page.sh scripts/guard.py scripts/deny-args.sh scripts/session-marker.sh scripts/test-guard.sh scripts/t2pr scripts/test-modes.sh scripts/guard-check.sh scripts/test-delivery-skills.sh scripts/test-install.sh scripts/test-doctor.sh scripts/drift.py scripts/drift.sh scripts/test-drift.sh scripts/repo-add.sh scripts/test-repo-add.sh scripts/feedback.sh scripts/test-feedback.sh scripts/lint-docs.py scripts/check-frontmatter.py scripts/test-frontmatter.sh install.sh .github/skills/start-work/scripts/new-worktree.sh .github/skills/finish-work/scripts/worktree-status.sh .github/skills/finish-work/scripts/remove-worktree.sh .github/skills/verify-change/scripts/worktree.sh; do
  [ -x "$root/$f" ] || { echo "$f is not executable" >&2; exit 1; }
done
"$root/scripts/test-pr-page.sh" >/dev/null || { echo "pr page tests failed" >&2; exit 1; }
"$root/scripts/test-guard.sh" >/dev/null || { echo "guard tests failed" >&2; exit 1; }
"$root/scripts/test-modes.sh" >/dev/null || { echo "mode tests failed" >&2; exit 1; }
"$root/scripts/test-delivery-skills.sh" >/dev/null || { echo "delivery skill tests failed" >&2; exit 1; }
"$root/scripts/test-install.sh" >/dev/null || { echo "install tests failed" >&2; exit 1; }
"$root/scripts/test-doctor.sh" >/dev/null || { echo "doctor tests failed" >&2; exit 1; }
"$root/scripts/test-drift.sh" >/dev/null || { echo "drift tests failed" >&2; exit 1; }
"$root/scripts/test-feedback.sh" >/dev/null || { echo "feedback tests failed" >&2; exit 1; }
"$root/scripts/test-repo-add.sh" >/dev/null || { echo "repo-add tests failed" >&2; exit 1; }
for s in t2pr-feedback feedback-to-ticket; do
  grep -q "^name: $s\$" "$root/.github/skills/$s/SKILL.md" || { echo "bad $s skill name" >&2; exit 1; }
done
# Shipped skills run from any engine path: no machine-specific skill paths or home folders.
if grep -rn -E '~/\.(agents|copilot|claude)/skills/[a-z-]+/scripts|/Users/[a-z]' "$root/.github/skills" >/dev/null; then
  grep -rn -E '~/\.(agents|copilot|claude)/skills/[a-z-]+/scripts|/Users/[a-z]' "$root/.github/skills" >&2
  echo "shipped skills must not name a machine-specific path" >&2; exit 1
fi

tmp_root=${TMPDIR:-/tmp}
tmp_root=${tmp_root%/}
tmp=$tmp_root/t2pr-check-$$
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp"
T2PR_STATE_DIR=$tmp/state; export T2PR_STATE_DIR   # session markers from launcher tests stay in tmp
T2PR_CONFIG_DIR=$tmp/config; export T2PR_CONFIG_DIR   # never read the real mode file
cp -R "$root/templates" "$root/scripts" "$tmp/"
"$tmp/scripts/init-task.sh" PROJ-999 unknown "Handle 'orders' & returns" >/dev/null
grep -q 'ticket: "PROJ-999"' "$tmp/tasks/PROJ-999/unknown/status.yaml"
grep -q 'tracker_ref: "PROJ-999"' "$tmp/tasks/PROJ-999/unknown/status.yaml"
grep -q "title: 'Handle ''orders'' & returns'" "$tmp/tasks/PROJ-999/unknown/status.yaml"
grep -q "# PROJ-999 - Handle 'orders' & returns" "$tmp/tasks/PROJ-999/intake.md"

# Ticket refs: Jira keys and URLs, GitHub #n, owner/repo#n and issue URLs map to one task folder.
check_ref() {
  got=$("$tmp/scripts/ticket-ref.sh" "$1" | tr '\t' ' ') && [ "$got" = "$2" ] || {
    echo "ticket-ref.sh $1 gave '$got', want '$2'" >&2
    exit 1
  }
}
check_ref proj-12 'PROJ-12 PROJ-12'
check_ref 'https://example.atlassian.net/browse/PROJ-12?focus=1' 'PROJ-12 PROJ-12'
check_ref 'https://example.atlassian.net/browse/GH-10' 'GH-10 GH-10'
check_ref 'a/web#17' 'A--WEB-17 a/web#17'
check_ref 'b/web#17' 'B--WEB-17 b/web#17'
check_ref 'a-b/c#17' 'A-B--C-17 a-b/c#17'
check_ref 'a/b-c#17' 'A--B-C-17 a/b-c#17'
check_ref '#12' 'GH-12 #12'
check_ref gh-12 'GH-12 #12'
check_ref 'o/example-service#34' 'O--EXAMPLE-SERVICE-34 o/example-service#34'
check_ref 'https://github.com/o/r.js/issues/56#issuecomment-1' 'O--R.JS-56 o/r.js#56'
for bad in 'o/r#abc' '#1a' 'https://github.com/o/r/pull/5' 'an idea'; do
  if "$tmp/scripts/ticket-ref.sh" "$bad" >/dev/null 2>&1; then
    echo "ticket-ref.sh must reject '$bad'" >&2
    exit 1
  fi
done
"$tmp/scripts/init-task.sh" 'https://github.com/o/example-service/issues/34' unknown "GitHub issue" >/dev/null
grep -q 'ticket: "O--EXAMPLE-SERVICE-34"' "$tmp/tasks/O--EXAMPLE-SERVICE-34/unknown/status.yaml" &&
  grep -q 'tracker_ref: "o/example-service#34"' "$tmp/tasks/O--EXAMPLE-SERVICE-34/unknown/status.yaml" || {
  echo "init-task.sh must map a GitHub issue URL to its task folder and keep the ref" >&2
  exit 1
}
[ "$("$tmp/scripts/ticket-ref.sh" o--example-service-34 "$tmp" | cut -f2)" = 'o/example-service#34' ] || {
  echo "ticket-ref.sh must resolve an existing task folder to its saved tracker_ref" >&2
  exit 1
}
printf 'tracker:\n  kind: "jira"\n' >"$tmp/repositories.local.yaml"
[ "$("$tmp/scripts/ticket-ref.sh" gh-12 "$tmp" | cut -f2)" = 'GH-12' ] || {
  echo "ticket-ref.sh must read a quoted tracker kind" >&2
  exit 1
}
rm "$tmp/repositories.local.yaml"
if "$tmp/scripts/init-task.sh" 'o/r#abc' unknown "Bad" >/dev/null 2>&1; then
  echo "init-task.sh must reject a malformed GitHub ref" >&2
  exit 1
fi

COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -s "shape 'this' & that" | grep -q 'Shape a ticket'
shape_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -s "shape 'this' & that" 2>&1)
printf '%s\n' "$shape_out" | grep -Fq -- "--name Shape: shape 'this' & that" || {
  echo "start-ticket.sh -s must name the session (got: $shape_out)" >&2; exit 1; }
printf '%s\n' "$shape_out" | grep -Fq -- "Workbench checkout: $tmp" || {
  echo "start-ticket.sh must pass the workbench checkout for shaping" >&2
  exit 1
}
printf '%s\n' "$shape_out" | grep -Fq -- ' --allow-all ' &&
  printf '%s\n' "$shape_out" | grep -Fq -- 'WARNING: --allow-all removes confirmation prompts' || {
  echo "start-ticket.sh must enable and warn about allow-all for ideas" >&2
  exit 1
}
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -x "explore 'this' & that" | grep -q 'Explore this idea' || {
  echo "start-ticket.sh -x must explore, not shape" >&2
  exit 1
}
# Route flags: -w / -l go to pr-explain, -f to feedback, -h prints the help.
mkdir -p "$tmp/copilot-home/hooks"
printf '{"hooks":{"preToolUse":[{"bash":"python3 %s/scripts/guard.py"}]}}\n' "$tmp" > "$tmp/copilot-home/hooks/t2pr-guard.json"
COPILOT_HOME=$tmp/copilot-home; export COPILOT_HOME   # prsum needs the guard hook
route_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -w o/r#42 2>&1)
printf '%s\n' "$route_out" | grep -Fq 'pr-explain skill on o/r#42.' &&
  printf '%s\n' "$route_out" | grep -Fq -- '--name PR o/r#42' || {
  echo "kickoff -w must explain the PR (got: $route_out)" >&2; exit 1; }
route_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -e high -l o/r#42 2>&1)
printf '%s\n' "$route_out" | grep -Fq 'pr-explain skill on o/r#42 at level 2.' &&
  printf '%s\n' "$route_out" | grep -Fq -- '--name Learn o/r#42' &&
  printf '%s\n' "$route_out" | grep -Fq -- '--reasoning-effort high' || {
  echo "kickoff -l must ask for level 2 and keep the effort (got: $route_out)" >&2; exit 1; }
help_out=$("$tmp/scripts/start-ticket.sh" -h 2>&1) || { echo "kickoff -h must exit 0" >&2; exit 1; }
for want in 'kickoff -s' 'kickoff -x' 'kickoff -a' 'kickoff -w <PR>' 'kickoff -w --resume' 'kickoff -l' 'kickoff -v' 'kickoff -f'; do
  printf '%s\n' "$help_out" | grep -Fq -- "$want" || { echo "kickoff -h must list: $want" >&2; exit 1; }
done
if "$tmp/scripts/start-ticket.sh" -v >/dev/null 2>&1; then
  echo "kickoff -v must need a target" >&2; exit 1
fi
if "$tmp/scripts/start-ticket.sh" "idea with no mode flag" >/dev/null 2>&1; then
  echo "start-ticket.sh must require -s or -x for an idea" >&2
  exit 1
fi
if COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-998 >/dev/null 2>&1; then
  echo "start-ticket.sh must fail without a registry" >&2
  exit 1
fi

mkdir -p "$tmp/repo-clones/example-service" "$tmp/wt-root"
cat > "$tmp/repositories.local.yaml" << EOF
repos_root: $tmp/repo-clones   # optional; per-repo path: can be relative to this, or absolute to override
worktrees_root: $tmp/wt-root

repositories:
  example-service:
    path: example-service   # relative to repos_root, or an absolute path elsewhere
    default_branch: main
EOF
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-996 example-service 2>&1 | grep -q "does not exist" && {
  echo "start-ticket.sh must strip inline # comments from repositories.local.yaml" >&2
  exit 1
}
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-996 example-service 2>&1 | grep -q -- "--add-dir $tmp/repo-clones" || {
  echo "start-ticket.sh must add-dir repos_root" >&2
  exit 1
}
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-996 example-service 2>&1 | grep -q -- "--add-dir $tmp/wt-root" || {
  echo "start-ticket.sh must add-dir worktrees_root" >&2
  exit 1
}
nohook_out=$(COPILOT_HOME=$tmp/no-copilot-home COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-996 example-service 2>&1)
printf '%s\n' "$nohook_out" | grep -Fq -- '--deny-tool shell(git push:*)' &&
  printf '%s\n' "$nohook_out" | grep -Fq -- '--deny-tool shell(gh pr merge:*)' || {
  echo "without the guard hook, start-ticket.sh must deny the ask lines (no prompt can show)" >&2
  exit 1
}
mkdir -p "$tmp/fake-home/hooks"
printf '{"hooks":{"postToolUse":[{"bash":"echo scripts/guard.py"}]}}\n' > "$tmp/fake-home/hooks/t2pr-guard.json"
COPILOT_HOME=$tmp/fake-home "$tmp/scripts/deny-args.sh" kickoff | grep -Fqx 'shell(git push:*)' || {
  echo "deny-args.sh: a hook file that only names guard.py, not as preToolUse, must keep the ask denies" >&2
  exit 1
}
launch_out=$(COPILOT_HOME=$tmp/copilot-home COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" PROJ-996 example-service 2>&1)
printf '%s\n' "$launch_out" | grep -Fq -- "--add-dir $tmp" || {
  echo "start-ticket.sh must add-dir the workbench checkout" >&2
  exit 1
}
printf '%s\n' "$launch_out" | grep -Fq -- "Workbench checkout: $tmp" || {
  echo "start-ticket.sh must pass the workbench checkout for tickets" >&2
  exit 1
}
adhoc_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -a "fix the typo in the banner" example-service 2>&1)
printf '%s\n' "$adhoc_out" | grep -Fq 'Ad-hoc task ADHOC-1 in example-service, no tracker ticket' &&
  printf '%s\n' "$adhoc_out" | grep -Fq -- '--name ADHOC-1 · fix the typo in the banner' &&
  grep -Fq 'tracker_ref: "none"' "$tmp/tasks/ADHOC-1/example-service/status.yaml" 2>/dev/null || {
  echo "kickoff -a must create ADHOC-1 with no tracker (got: $adhoc_out)" >&2; exit 1; }
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -a "second job" example-service 2>&1 | grep -Fq 'Ad-hoc task ADHOC-2' || {
  echo "kickoff -a must take the next free ADHOC number" >&2; exit 1; }
resume_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" ADHOC-1 example-service 2>&1)
printf '%s\n' "$resume_out" | grep -Fq 'Handle ADHOC-1 (tracker ref none).' &&
  printf '%s\n' "$resume_out" | grep -Fq -- '--name ADHOC-1 · fix the typo in the banner' || {
  echo "kickoff ADHOC-1 must resume the ad-hoc task with no tracker, named by its title (got: $resume_out)" >&2; exit 1; }
rm -rf "$tmp/tasks/ADHOC-1" "$tmp/tasks/ADHOC-2"
verify_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -v 42 example-service 2>&1)
printf '%s\n' "$verify_out" | grep -Fq 'Use the verify-change skill on 42 in example-service.' &&
  printf '%s\n' "$verify_out" | grep -Fq -- '--name Verify example-service#42' &&
  printf '%s\n' "$verify_out" | grep -Fq -- "-C $tmp/repo-clones" || {
  echo "kickoff -v must start verify-change in the repo clone (got: $verify_out)" >&2; exit 1; }
# --here (the /kickoff skill): no new Copilot; marks the chat's pid and prints folders and task.
here_out=$(COPILOT_BIN=false T2PR_SESSION_PID=$$ "$tmp/scripts/start-ticket.sh" --here PROJ-996 example-service 2>&1)
printf '%s\n' "$here_out" | grep -Fq 't2pr session on' &&
  printf '%s\n' "$here_out" | grep -Fq "Repo folder: $tmp/repo-clones" &&
  printf '%s\n' "$here_out" | grep -Fq "Folder: /add-dir $tmp" &&
  printf '%s\n' "$here_out" | grep -Fq 'Task: ' &&
  printf '%s\n' "$here_out" | grep -Fq 'Handle PROJ-996.' &&
  printf '%s\n' "$here_out" | grep -Fq 'Name: /rename PROJ-996 · example-service' &&
  grep -Fq "T2PR_TASK_DIR=$tmp/tasks/PROJ-996/example-service" "$T2PR_STATE_DIR/sessions/$$" 2>/dev/null || {
  echo "kickoff --here must mark the chat pid and print folders and task (got: $here_out)" >&2; exit 1; }
rm -f "$T2PR_STATE_DIR/sessions/$$"
T2PR_SESSION_PID=$$ "$tmp/scripts/start-ticket.sh" --here -w o/r#42 2>&1 | grep -Fq '/pr-explain o/r#42' || {
  echo "kickoff --here -w must point to the pr-explain skill" >&2; exit 1; }
gh_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" 'https://github.com/o/example-service/issues/7' example-service 2>&1)
printf '%s\n' "$gh_out" | grep -Fq 'Handle O--EXAMPLE-SERVICE-7 (tracker ref o/example-service#7).' || {
  echo "start-ticket.sh must launch a GitHub issue URL as its task folder and ref" >&2
  exit 1
}
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" '#7' example-service 2>&1 | grep -Fq 'Handle GH-7 (tracker ref #7).' || {
  echo "start-ticket.sh must launch #n as GH-n" >&2
  exit 1
}
printf '%s\n' "$launch_out" | grep -Fq -- ' --allow-all ' &&
  printf '%s\n' "$launch_out" | grep -Fq -- 'WARNING: --allow-all removes confirmation prompts' &&
  printf '%s\n' "$launch_out" | grep -Fq -- '--deny-tool shell(gh pr close:*)' || {
  echo "start-ticket.sh must enable and warn about allow-all while retaining explicit denies" >&2
  exit 1
}
# Every kickoff line of deny.txt reaches the launch, and nothing else adds denies.
want_denies=$(COPILOT_HOME=$tmp/copilot-home "$tmp/scripts/deny-args.sh" kickoff | grep -c -- '--deny-tool')
got_denies=$(printf '%s\n' "$launch_out" | grep -o -- '--deny-tool' | wc -l | tr -d ' ')
[ "$want_denies" = "$got_denies" ] &&
  ! printf '%s\n' "$launch_out" | grep -Fq -- 'shell(git push:*)' &&
  ! printf '%s\n' "$launch_out" | grep -Fq -- 'shell(gh pr create:*)' &&
  ! printf '%s\n' "$launch_out" | grep -Fq -- 'shell(acli jira workitem create:*)' &&
  printf '%s\n' "$launch_out" | grep -Fq -- '--deny-tool shell(acli jira workitem delete:*)' || {
  echo "start-ticket.sh must pass exactly the kickoff lines of deny.txt, no ask lines ($got_denies of $want_denies)" >&2
  exit 1
}
ls "$T2PR_STATE_DIR"/sessions/* >/dev/null 2>&1 &&
  grep -l "T2PR_TASK_DIR=$tmp/tasks/[A-Z0-9-]*/example-service" "$T2PR_STATE_DIR"/sessions/* >/dev/null || {
  echo "start-ticket.sh must write a session marker with the ticket's task folder" >&2
  exit 1
}
rm -f "$tmp/repositories.local.yaml"

mkdir -p "$tmp/scan-root/real-repo" "$tmp/scan-root/fake-workbench/.github/skills/ticket-workflow" "$tmp/scan-root/fake-workbench/scripts"
git init -q "$tmp/scan-root/real-repo"
git init -q "$tmp/scan-root/fake-workbench"
touch "$tmp/scan-root/fake-workbench/.github/skills/ticket-workflow/SKILL.md" "$tmp/scan-root/fake-workbench/scripts/start-ticket.sh"
register_out=$("$tmp/scripts/register-repos.sh" "$tmp/scan-root")
printf '%s\n' "$register_out" | grep -q '^  real-repo:' || {
  echo "register-repos.sh must list a real git clone" >&2
  exit 1
}
if printf '%s\n' "$register_out" | grep -q 'fake-workbench'; then
  echo "register-repos.sh must skip a clone of the workbench itself" >&2
  exit 1
fi

"$tmp/scripts/init-task.sh" PROJ-997 unknown "Second test ticket" >/dev/null
sed 's/^state: in_progress/state: blocked/' "$tmp/tasks/PROJ-997/unknown/status.yaml" > "$tmp/tasks/PROJ-997/unknown/status.yaml.new"
mv "$tmp/tasks/PROJ-997/unknown/status.yaml.new" "$tmp/tasks/PROJ-997/unknown/status.yaml"
printf '\nSomething learned.\n' >> "$tmp/tasks/PROJ-997/learning.md"
"$tmp/scripts/init-task.sh" PROJ-997 other-repo "Renamed title" >/dev/null
[ -f "$tmp/tasks/PROJ-997/other-repo/plan.md" ] && [ ! -e "$tmp/tasks/PROJ-997/other-repo/intake.md" ] &&
  grep -q 'Second test ticket' "$tmp/tasks/PROJ-997/intake.md" &&
  grep -q 'Something learned' "$tmp/tasks/PROJ-997/learning.md" || {
  echo "init-task.sh must add a repo folder and keep the shared ticket files" >&2
  exit 1
}
if "$tmp/scripts/init-task.sh" PROJ-997 other-repo "Again" >/dev/null 2>&1; then
  echo "init-task.sh must refuse an existing repo folder" >&2
  exit 1
fi
mkdir -p "$tmp/tasks/PROJ-995"
printf 'ticket: "PROJ-995"\nrepository: "flat-repo"\nstate: closed\n' > "$tmp/tasks/PROJ-995/status.yaml"
if "$tmp/scripts/init-task.sh" PROJ-995 flat-repo "Flat" >/dev/null 2>&1; then
  echo "init-task.sh must refuse a repo that already has a flat task" >&2
  exit 1
fi

status_out=$("$tmp/scripts/status.sh")
for row in 'PROJ-997.*other-repo' 'PROJ-995.*flat-repo'; do
  printf '%s\n' "$status_out" | grep -q "$row" || {
    echo "status.sh must list nested and flat tasks: $row" >&2
    exit 1
  }
done
first_ticket=$(printf '%s\n' "$status_out" | sed -n '2p' | awk '{print $1}')
[ "$first_ticket" = "PROJ-997" ] || {
  echo "status.sh must sort blocked before in_progress" >&2
  exit 1
}
status_out=$("$tmp/scripts/status.sh" 'o/example-service#34')
printf '%s\n' "$status_out" | grep -q '^O--EXAMPLE-SERVICE-34 ' &&
  ! printf '%s\n' "$status_out" | grep -q '^PROJ-99' || {
  echo "status.sh <ref> must show only that ticket" >&2
  exit 1
}

learnings_out=$("$tmp/scripts/learnings.sh")
printf '%s\n' "$learnings_out" | grep -q '### PROJ-997' || {
  echo "learnings.sh missed a ticket with real content" >&2
  exit 1
}
if printf '%s\n' "$learnings_out" | grep -q '### PROJ-999'; then
  echo "learnings.sh must skip an untouched learning.md" >&2
  exit 1
fi

filtered_out=$("$tmp/scripts/learnings.sh" nonexistent-keyword-xyz)
if printf '%s\n' "$filtered_out" | grep -q '### PROJ-997'; then
  echo "learnings.sh keyword filter must exclude non-matching tickets" >&2
  exit 1
fi
filtered_out=$("$tmp/scripts/learnings.sh" learned)
printf '%s\n' "$filtered_out" | grep -q '### PROJ-997' || {
  echo "learnings.sh keyword filter must include matching tickets" >&2
  exit 1
}

pr_out=$(COPILOT_BIN=echo "$tmp/scripts/pr-explain.sh" https://github.com/o/r/pull/42/files 2 focus on tests 2>&1)
printf '%s\n' "$pr_out" | grep -Fq 'pr-explain skill on o/r#42 at level 2. Instructions: focus on tests' || {
  echo "pr-explain.sh must parse a PR URL, level and instructions" >&2
  exit 1
}
printf '%s\n' "$pr_out" | grep -Fq -- ' --allow-all ' &&
  printf '%s\n' "$pr_out" | grep -Fq -- 'WARNING: --allow-all removes confirmation prompts' &&
  printf '%s\n' "$pr_out" | grep -Fq -- '--deny-tool shell(git push:*)' || {
  echo "pr-explain.sh must enable and warn about allow-all while retaining explicit denies" >&2
  exit 1
}
git init -q "$tmp/pr-clone"
git -C "$tmp/pr-clone" remote add origin git@github.com:o/clone.git
pr_out=$(cd "$tmp/pr-clone" && COPILOT_BIN=echo "$tmp/scripts/pr-explain.sh" '#7')
printf '%s\n' "$pr_out" | grep -Fq 'pr-explain skill on o/clone#7.' || {
  echo "pr-explain.sh must resolve a bare number from the cwd origin" >&2
  exit 1
}
git -C "$tmp/pr-clone" remote set-url origin /some/local.bundle
if (cd "$tmp/pr-clone" && COPILOT_BIN=echo "$tmp/scripts/pr-explain.sh" 7 >/dev/null 2>&1 < /dev/null); then
  echo "pr-explain.sh must reject a non-GitHub origin with no registry" >&2
  exit 1
fi
mkdir -p "$tmp/pick-root" "$tmp/fake-bin"
git init -q "$tmp/pick-root/svc-a"
git -C "$tmp/pick-root/svc-a" remote add origin https://github.com/o/svc-a.git
git init -q "$tmp/pick-root/svc-b"
git -C "$tmp/pick-root/svc-b" remote add origin git@github.com:o/svc-b.git
printf 'repos_root: %s\n\nrepositories:\n  svc-a:\n    path: svc-a\n  svc-b:\n    path: svc-b\n' "$tmp/pick-root" > "$tmp/repositories.local.yaml"
printf '#!/bin/sh\ncase "$*" in *o/svc-b*) echo "Fix retries (merged)" ;; *) exit 1 ;; esac\n' > "$tmp/fake-bin/gh"
chmod +x "$tmp/fake-bin/gh"
pick_out=$(cd "$tmp/pr-clone" && printf '\n' | PATH="$tmp/fake-bin:$PATH" COPILOT_BIN=echo "$tmp/scripts/pr-explain.sh" 7 2>&1)
printf '%s\n' "$pick_out" | grep -Fq 'Fix retries (merged)' && printf '%s\n' "$pick_out" | grep -Fq 'pr-explain skill on o/svc-b#7.' || {
  echo "pr-explain.sh must list PR titles and default to the only repo that has the PR" >&2
  printf '%s\n' "$pick_out" >&2
  exit 1
}
rm -f "$tmp/repositories.local.yaml"
if COPILOT_BIN=echo "$tmp/scripts/pr-explain.sh" o/r#abc >/dev/null 2>&1; then
  echo "pr-explain.sh must reject a non-numeric PR" >&2
  exit 1
fi

mkdir -p "$tmp/visual-bin" "$tmp/visual"
cat > "$tmp/visual-bin/gh" <<'EOF'
#!/bin/sh
case "$*" in
  'pr diff'*) printf 'diff --git a/A.java b/A.java\n--- a/A.java\n+++ b/A.java\n@@ -1,2 +1,2 @@\n class A {\n-  int x;\n+  int y;\n' ;;
  'pr view'*) echo abc123 ;;
  *'contents/A.java?ref=abc123') printf 'class A {\n  int y;\n}\n' ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/visual-bin/gh"
printf '#!/bin/sh\nexit 0\n' > "$tmp/visual-bin/code"
chmod +x "$tmp/visual-bin/code"
printf '{"repo":"o/r","number":5,"head":"abc123","title":"T","summary":"G","why":"W","watch":[{"title":"D1","level":"Low","text":"t"}],"changes":[{"title":"C","before":"b","after":"a","does":"d","cost":"c","steps":[{"title":"S","file":"A.java","line":2,"note":"N","hunks":["int y"]},{"title":"U","file":"A.java","line":3,"end":3,"note":"N","show":[1,3]}]}]}' > "$tmp/visual/steps.json"
PATH="$tmp/visual-bin:$PATH" "$tmp/scripts/pr-visual.py" "$tmp/visual/steps.json" none >/dev/null &&
  grep -Fq '<div class="r add hl"><span class=no>2</span><span class=sg>+</span><span class=tx>  int y;</span>' "$tmp/visual/explain.html" &&
  grep -Fq '<div class="r ctx hl"><span class=no>3</span><span class=sg></span><span class=tx>}</span>' "$tmp/visual/explain.html" &&
  grep -Fq '<b>D1 <span class="lvl Low">Low</span></b>t' "$tmp/visual/explain.html" &&
  grep -Fq 'https://github.com/o/r/blob/abc123/A.java#L2' "$tmp/visual/explain.html" &&
  [ ! -e "$tmp/visual/.tours" ] || {
  echo "pr-visual.py page must hold its code rows, links and watch points, and skip the tour" >&2
  exit 1
}
PATH="$tmp/visual-bin:$PATH" "$tmp/scripts/pr-visual.py" "$tmp/visual/steps.json" b >/dev/null &&
  grep -Fq '"contents": "class A {\n  int y;\n}\n"' "$tmp/visual/.tours/pr.tour" || {
  echo "pr-visual.py b must write a tour with head contents" >&2
  exit 1
}
sed 's/int y"/no such hunk"/' "$tmp/visual/steps.json" > "$tmp/visual/bad.json"
if PATH="$tmp/visual-bin:$PATH" "$tmp/scripts/pr-visual.py" "$tmp/visual/bad.json" none >/dev/null 2>&1; then
  echo "pr-visual.py must fail when no hunk matches" >&2
  exit 1
fi
sed 's/abc123/old999/' "$tmp/visual/steps.json" > "$tmp/visual/moved.json"
if PATH="$tmp/visual-bin:$PATH" "$tmp/scripts/pr-visual.py" "$tmp/visual/moved.json" none >/dev/null 2>&1; then
  echo "pr-visual.py must fail when the PR head moved" >&2
  exit 1
fi

noarg_out=$(COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh")
printf '%s\n' "$noarg_out" | grep -q 'PROJ-997' || {
  echo "start-ticket.sh with no arguments must show status.sh output" >&2
  exit 1
}

# Every launcher refuses an unknown effort before it starts anything (defaults: scripts/models.sh).
for cmd in "start-ticket.sh -e bogus PROJ-1" "pr-explain.sh -e bogus 1" "pr-page.sh start $tmp"; do
  set +e
  out=$(PRSUM_EFFORT=bogus COPILOT_BIN=false sh -c "\"$tmp/scripts/\"$cmd" 2>&1); code=$?
  set -e
  [ "$code" = 2 ] && printf '%s\n' "$out" | grep -q 'invalid effort: bogus' || {
    echo "$cmd: must exit 2 with 'invalid effort' (exit $code: $out)" >&2
    exit 1
  }
done
COPILOT_BIN=echo "$tmp/scripts/start-ticket.sh" -e xhigh -x "an idea" 2>&1 | grep -q -- '--reasoning-effort xhigh' || {
  echo "start-ticket.sh must pass a valid effort to copilot" >&2
  exit 1
}

# Doc lint: lifecycle step counts and table columns, and proof that it catches both.
python3 -I "$root/scripts/lint-docs.py" "$root" || { echo "doc lint failed" >&2; exit 1; }
mkdir -p "$tmp/lint/.github/skills/ticket-workflow"
cp "$root/.github/skills/ticket-workflow/SKILL.md" "$tmp/lint/.github/skills/ticket-workflow/"
printf 'Eleven phases.\n\n| a | b |\n|---|---|---|\n\n```\n| x |\n|---|---|\n```\n' > "$tmp/lint/README.md"
lint_out=$(python3 -I "$root/scripts/lint-docs.py" "$tmp/lint") && { echo "doc lint must fail on a bad README" >&2; exit 1; }
[ "$(printf '%s\n' "$lint_out" | wc -l | tr -d ' ')" = 2 ] &&
  printf '%s\n' "$lint_out" | grep -q "README.md:1: says 'Eleven phases'" &&
  printf '%s\n' "$lint_out" | grep -q 'README.md:3: table header has 2 cells, separator 3' || {
  echo "doc lint must report the count and the table, not the fenced table: $lint_out" >&2
  exit 1
}

# Context budgets: these files load into sessions, so growth costs every session. Prune before raising.
over_budget() {
  printf 'context budget: %s is %s, limit %s; prune before adding\n' "$1" "$2" "$3" >&2
  budget_failed=1
}
budget_failed=0
size=$(wc -c < "$root/AGENTS.md" | tr -d ' ')
[ "$size" -le 6000 ] || over_budget AGENTS.md "$size bytes" 6000
for f in "$root"/.github/skills/*/*.md; do
  size=$(wc -c < "$f" | tr -d ' ')
  [ "$size" -le 15000 ] || over_budget "${f#$root/}" "$size bytes" 15000
done
size=$(cat "$root"/.github/skills/*/SKILL.md "$root"/.github/agents/*.md | grep '^description:' | wc -c | tr -d ' ')
[ "$size" -le 2000 ] || over_budget "skill/agent descriptions" "$size bytes" 2000
for f in "$root"/examples/workbench/knowledge/*.md; do   # data repos run their own checks
  [ -f "$f" ] || continue
  lines=$(wc -l < "$f" | tr -d ' ')
  [ "$lines" -le 160 ] || over_budget "${f#$root/}" "$lines lines" 160
done
global="$HOME/.copilot/copilot-instructions.md"
if [ -f "$global" ] && [ "$(wc -c < "$global")" -gt 20000 ]; then
  echo "warning: $global is $(wc -c < "$global") bytes, over 20000; it loads into every session" >&2
fi
[ "$budget_failed" -eq 0 ] || exit 1

echo "workbench checks passed"
