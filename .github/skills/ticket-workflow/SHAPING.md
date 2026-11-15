# Shaping and exploring

Both modes work in `proposals/<slug>/` before any ticket exists.

## Shaping a new ticket

Use this when there is an idea but no ticket ref. It ends by creating the ticket, after which step 1
of [SKILL.md](SKILL.md) runs normally. Set `phase: shaping` in the proposal, not in `status.yaml`,
because no task directory exists yet.

1. **Frame**: before anything else, ask the user for context the idea text alone would not carry
   (the system or repo involved if known, urgency, who raised it, and any related tickets,
   documents or conversations). Wait for an answer, even "nothing else", before copying
   `templates/proposal.md` to `proposals/<slug>/proposal.md`, where `<slug>` is a short kebab-case
   name. Anything supporting the idea, exports, pasted documents, screenshots, sits beside it in the
   same directory, same as an epic pack. State in one paragraph what happens today and who it
   affects. Complete when the problem is stated without naming a solution.
2. **Check**: confirm the problem is real before drafting anything. Search the tracker for a ticket
   that already covers it, read the target epic and its recent children with the `tracker` skill,
   and read
   the owning repository to confirm current behaviour. Fill the evidence table, labelling every row
   fact or assumption. Complete when the problem statement rests on sources rather than assumption,
   and no existing ticket duplicates it.
3. **Shape**: fill the shape table. `Story` or `Task` for new or changed behaviour, `Subtask` only
   under an existing parent, `Bug` when production behaviour is already wrong, `Spike` when the
   deliverable is an answer rather than a change. Split only where a slice is independently
   valuable; sequence alone is not a reason to split. Complete when type, parent and owning
   repository are decided and any split is justified.
4. **Grill**: use `grilling`. One question at a time, and only questions that could change the type,
   the scope or the acceptance criteria. Record answers in the open questions table. Complete when
   every remaining unknown is safe to carry into the ticket as an open question.
5. **Draft**: write the body to the shape for its type in the `tracker` skill's `TICKET-TEMPLATE.md`.
   Acceptance criteria state observable behaviour a tester can run without reading the code. Carry
   unknowns through as open questions rather than inventing decisions. Read nearby tickets for
   vocabulary and naming, not for structure; most carry no description or unstructured prose, so
   copying their structure lowers quality.
6. **Approve and create**: present the draft and stop. On approval, create it with the `tracker`
   skill and verify the persisted ticket. Record the key or issue ref under `Created as`. Never
   create or update tracker issues without explicit approval for that specific action.
7. **Enter the lifecycle**: run `scripts/init-task.sh <REF> <REPO> "<TITLE>"` and cite
   `proposals/<slug>/proposal.md` in `intake.md` under Sources. The proposal records why the ticket
   exists. Do not restate it in the task records.

## Exploring an idea

Use this to investigate a rough idea or question against the codebase before deciding whether it
deserves a ticket at all. Unlike Shaping, this never creates a ticket and never enters the
lifecycle; it only produces evidence and a recommendation for a later Shaping pass to act on.

1. **Frame**: ask the user what idea or question they want explored, why now, and which
   repository if known. Wait for an answer, then copy `templates/research.md` to
   `proposals/<slug>/research.md`, same slug convention as Shaping.
2. **Investigate**: read the relevant repositories directly (code structure, existing patterns,
   boundaries and dependent repos) plus `knowledge/`, `external/` and prior tracker history via
   the `tracker` skill. Fill the evidence table, labelling every row fact or assumption, and name the
   boundaries and dependencies touched. Then run the [`discover`](../discover/SKILL.md) skill with
   the idea as the problem, folder `proposals/<slug>/discover/`, and cite `card.md` in the
   research doc.
3. **Conclude**: fill the verdict table: whether this is a ticket candidate (with a rough type
   and one-line scope), not needed, or needs more research, and list the open questions a future
   ticket would have to answer.
4. **Stop**: present the research doc and verdict, then stop. Do not copy `templates/proposal.md`,
   run `init-task.sh`, or otherwise start the lifecycle. If the user later decides to pursue it,
   continue from Shaping a new ticket's Frame step, citing `proposals/<slug>/research.md` in the
   Check step's evidence table instead of re-researching.
