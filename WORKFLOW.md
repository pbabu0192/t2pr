
# How a ticket flows

The diagram in the README is the map. This is the explanation: what actually happens at each step,
in plain language, and why it's shaped that way. The authority is
[`.github/skills/ticket-workflow/SKILL.md`](.github/skills/ticket-workflow/SKILL.md); this file
exists so you don't have to read that to remember what a step means.

```mermaid
flowchart TD
    start(["kickoff &lt;something&gt;"]) --> keytype{"What did you hand it?"}
    keytype -- "no ticket key, just an idea" --> shape["Shaping\nTurns an idea into a well-formed ticket.\nChecks the tracker first, so nothing gets duplicated.\n📄 proposal.md"]
    keytype -- "an Epic key" --> epic["Onboarding an epic\nGathers shared context once, for every ticket under it.\n📄 epics/&lt;EPIC&gt;/context.md"]
    keytype -- "a ticket key" --> resume

    shape -.->|"ticket created, with your approval"| resume
    epic -.->|"pack ready"| resume

    subgraph planning ["PLANNING: nothing built yet"]
        resume["1 · Resume\nReads status.yaml and picks up exactly where it stopped.\nNo file yet? Pulls the ticket summary and starts the task.\n📄 status.yaml"]
        intake["2 · Intake\nReads the ticket, its comments, links and parent epic.\nFlags a missing epic pack before going further.\n📄 intake.md"]
        recon["3 · Recon\nScoped by the ticket, never a broad sweep.\nEvery claim needs a citation: file/line, command output or doc.\n📄 evidence.md"]
        discover["4 · Discover\nParallel fresh helpers search 7 fixed places for every viable option.\nYou choose from the options card: Quick, Native, Long-term.\n📄 discover/card.md"]
        grill["5 · Grill\nOn the chosen option: shows every open decision with a default; you accept in bulk, then it grills the rest one at a time.\nEach answer cites evidence.md; a new dependency goes into the epic table right away.\n📄 decisions.md"]
        design["6 · Design\nPlans the chosen option.\nWrites slices, failure modes, and what gets logged, at what level.\n📄 plan.md"]
        pbreak["7 · Break\nParallel fresh sub-agents try to break the plan: evidence and failure, simpler options, cons and blast radius.\nA reader with only the plan says what it understood; a readiness check gives GO/NO-GO per slice.\nEvery finding gets fixed, accepted, rejected with evidence, or goes to you.\n📄 plan.md (Plan break)"]
        approve["8 · Approve\nPresents scope, options, recommendation and risks, then stops.\nNothing proceeds without your explicit go-ahead.\n📄 status.yaml (approvals)"]

        resume --> intake --> recon --> discover --> grill
        grill -- "answer names something to check" --> recon
        grill -- "chosen option rejected" --> discover
        grill -- "no open question left" --> design --> pbreak --> approve
    end

    design -- "a slice belongs to another repo" --> crossrepo["Cross-repo handoff\nStandalone spec for a fresh session there.\nGoal, source-backed context, exact files, guardrails, completion criteria.\n📄 cross-repo-handoff.md"]
    crossrepo --> pbreak

    approve == "approvals.implementation: true" ==> implement
    approve -.->|"the other repo's slice"| elsewhere(["Fresh session, that repo\nRuns its own Implement through Close there, out of scope here."])

    subgraph delivery ["DELIVERY: code changes now"]
        implement["9 · Implement\nWorks in a fresh worktree, only the approved slices.\nIf the plan doesn't hold, it stops and goes back instead of improvising.\n📄 status.yaml (branch)"]
        verify["10 · Verify\nRuns the smallest relevant checks, then offers an independent verify-change run.\nNever runs acceptance tests itself; gives you the command instead.\n📄 handoff.md (started), verify-report.md"]
        handoff["11 · Handoff\nReports changed files, known limitations and one suggested commit message.\nCommits, pushes, opens the PR after your yes at each prompt.\n📄 handoff.md (final)"]
        close["12 · Close\nRuns only after you confirm the work landed.\nDoes session-retro, writes learning.md, then asks before tearing down.\n📄 learning.md"]

        implement -- "plan doesn't hold" --> design
        implement --> verify --> handoff --> close
    end
```

## Entry points

**Shaping a new ticket.** For when there's an idea but no ticket key yet. It states the problem
without naming a solution, checks the tracker and the target epic so you never draft a duplicate, grills
you on type/scope/split, then drafts the ticket body from a BA's point of view. Nothing gets created
in the tracker without you approving that specific action. Once created, it hands off into Resume like any
other ticket.

**Onboarding an epic.** Runs once per epic, not once per ticket. It gathers the epic and its
children from the tracker, linked wiki pages (e.g. Confluence), and anything you hold outside both
(spreadsheets, slide decks), each source dated, so staleness is checkable later. It summarises what the epic
delivers in business language, carries forward decisions already taken elsewhere so a later ticket
doesn't reopen them, and names the open questions with an owner. Later tickets under the same epic
read this pack instead of re-deriving it.

## Planning: Resume through Approve, nothing built yet

**1 · Resume.** Reads `tasks/<TICKET>/<REPO>/status.yaml` and everything it references. That's the whole
resumability story: come back three days later, point the agent at the ticket, and it picks up
exactly where it stopped instead of re-asking what's already settled. If the file doesn't exist yet,
it pulls the ticket summary from the tracker and runs `init-task.sh` to create it.

**2 · Intake.** Reads the ticket itself, every comment, every link, and the parent epic context.
If the ticket sits under an epic with no pack yet, it says so and offers to build one before going
further; working from stale or missing epic context produces a plan that has to be redone. Done
when acceptance criteria, exclusions, stakeholders, dependencies and ambiguities are all accounted
for, not just read.

**3 · Recon.** Scoped strictly by what the ticket touches, never a general survey of the subject
area; a broad sweep before scope is fixed produces a pile of reading, not evidence. Loads the
workbench index, the specific `knowledge/`/`technologies/`/`external/` pages the ticket names, and
the owning repo's own docs. Every claim the plan will later rest on needs a citation: a file and
line, a command's output, or a primary doc. Where the repo and the workbench disagree, the repo
wins on how the code works; the drift gets logged and flagged to you, never silently patched over.

**4 · Discover.** First it traces the change end to end, citing each hop. Then it lays out every
viable option before anyone recommends one. One model in one pass finds only the options it thinks
are typical, so the search is split across fresh helpers that search 7 fixed places: the product at
our version, newer versions, our organisation, another layer, the wider world, a changed problem,
and a blind helper on a second model family. A script reads the build for versions, and another
script fails the run if any place has no record of what was searched. You get an options card with
three slots, Quick, Native and Long-term, each a different mechanism, each with its fit against the
acceptance criteria and a source; every other option is kept under Others. You choose; the agent
never chooses for you. Fast-track tickets run it in light mode, one helper.

**5 · Grill.** On the chosen option. Breadth first: one table of every open decision with a recommended default, so you
accept the easy ones in bulk. Then one question at a time, only on the ones that could actually move
scope, behaviour or design, not a checklist. Each answer is logged in `decisions.md` against the evidence it rests
on. If an answer names something unread, it loops back to Recon before continuing rather than
guessing. If an answer rejects the chosen option, it goes back to Discover. If an answer surfaces a dependency on another repo or on unscheduled work, that goes into
the epic's dependency table the moment it's found, not when implementation trips over it. Done when
no remaining open question could still change the outcome.
If the sweep shows fog (a question too vague to phrase, an answer waiting on someone outside the
session, an open contract between repos, or more decisions than one session holds), Grill stops and
proposes `/wayfinder`, with its map kept locally under `tasks/<TICKET>/map/`.

**6 · Design.** Plans the option you chose in Discover. Writes `plan.md` as slices with
failure modes and how each gets validated. Any new failure path or business event gets its logging
decided here, as part of the design, not bolted on after the ticket ships.

**Cross-repo handoff.** Whenever a slice belongs to a different repository, Design writes
`cross-repo-handoff.md` for it instead of folding it into `plan.md`: goal, source-backed context,
exact files and changes, exclusions, validation commands, guardrails, completion criteria and a
suggested commit plan. It's written to stand alone: whoever opens it, in a fresh session, in that
other repo, has none of this session's context. It still goes through Break and Approve alongside `plan.md`;
this doesn't skip the gate. Once approved, the local slices go to Implement here as normal; the
other repo's slice starts its own Implement-through-Close run over there, out of scope for this
ticket's delivery.

**7 · Break.** Before you see the plan, three fresh sub-agents on a strong model try to break it in
parallel: one hunts uncited claims and untraced failure paths, one looks for a simpler or existing
mechanism and YAGNI cuts, one lists the downsides and what else the change could break. Each finding
lands in `plan.md` under Plan break as fixed, accepted risk, rejected with counter-evidence, or yours
to decide. A fourth sub-agent reads **only** `plan.md` and writes in a few lines what it understood
(lane D): if a reader who was not there cannot follow the plan, it is not ready. Then a readiness
check answers, per slice, whether a developer could build it without guessing a file, function or
type (GO/NO-GO); a NO-GO goes back to Design. A failed lane is never read as "no findings". Any
material plan change, including a return from Implement, reruns it. Fast-track tickets get one
combined lane for the first three.

**8 · Approve.** Shows lane D's paraphrase first, so you can check the plan in a few lines
instead of reading all of it. Then the proposed scope, the options considered, a recommendation,
the unresolved risks, the plan-break outcome and any NO-GO slice for you to accept or fix, then
stops. This is a hard gate: `approvals.implementation` in `status.yaml` only
flips to `true` on your explicit go-ahead, and any tracker mutation this step wants to make (writing a
ticket or subtask) needs separate, specific approval, never implied by approving the plan.

## Delivery: Implement through Close, code changes now

**9 · Implement.** Opens a fresh worktree via `start-work` in the owning repository and executes
only the approved slices, nothing outside `plan.md`. If a slice turns out infeasible, or the code
reveals something the plan didn't account for, it stops: sets `blocked`, names what changed, logs it
in `evidence.md`, and goes back to Design rather than improvising past what you approved.

**10 · Verify.** Runs the smallest checks that actually cover the change, then asks whether to run
`verify-change`: a fresh-context verifier that proves each claim with runs and sweeps for breakage.
It gets the ticket's acceptance criteria and this workbench's `INDEX.md`, so it checks against the team's
knowledge and lessons, but never the plan or the agent's own reasoning. Proven defects get fixed
within the approved scope, at most two rounds. It never runs acceptance tests itself. It states the
exact command and asks you to run it, and only runs it if you explicitly say to. Commands, outcomes
and the verdict get recorded in `handoff.md`.

**11 · Handoff.** Reports the changed files, any known limitations, and one suggested commit message.
After your yes at Copilot's permission prompt, it commits, pushes and opens the PR; it approves or merges only when you ask. State moves to `handed_off`.

**12 · Close.** Only after you confirm the work actually landed. Runs `session-retro`, writes
`learning.md` (never earlier, since a lesson recorded before landing is a prediction, not a
finding), then asks separately before tearing the worktree down with `finish-work`. `state` only
reaches `closed` once that guarded teardown succeeds.

## The stop-and-notify mechanic

Before every stop, `phase`, `state`, `next_action` and `blocked_by` in `status.yaml` get updated so
Resume can pick the thread back up without re-deriving it. Whenever `state` becomes `waiting_human`
or `blocked`, it fires a system notification (`osascript`, visible on any macOS Space) and, if
`$HERDR_ENV` is set, an in-pane cue via `herdr` too. That's what lets you hand off a ticket and walk
away instead of babysitting a terminal; the agent tells you when it actually needs you, not the
other way round.
