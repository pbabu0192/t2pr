# Onboarding an epic

Use this when the ref is an epic (a Jira Epic, or a GitHub parent issue), or when a ticket's parent
epic has no pack under `epics/`. The pack is background a whole run of tickets shares, so it is
gathered once and reused, not rebuilt per ticket. The pack folder uses the epic's task-folder name
(`PROJ-10`, `GH-10`).

1. **Open the pack**: copy `templates/epic.md` to `epics/<EPIC>/context.md`. Everything else the
   epic needs, pasted documents, exports, diagrams, sits beside it in the same directory.
   `context.md` is the index into that directory.
2. **Gather**: read the epic and its children with the `tracker` skill. Read linked docs too
   (Confluence pages via its `JIRA.md`, linked repo docs or wikis for GitHub). Ask the user for
   anything held outside the tracker and its docs, such as BA spreadsheets or decks shared over
   chat, and save it into the directory.
   Record every source in the sources table with where it lives, the date pulled and who owns it.
   A source with no date cannot be checked for staleness later.
3. **Summarise**: write what the epic delivers in business language. Leave out code structure; that
   belongs to the repository. Where the epic introduces a term that collides with an existing one,
   add it to `knowledge/glossary.md` rather than the pack, because the collision outlives the epic.
4. **Carry decisions forward**: record decisions already taken elsewhere with where they were taken,
   so a later ticket does not reopen them. Mark any that later evidence has overtaken.
5. **Name the gaps**: fill the open questions table with what is still unanswered and who owns the
   answer. Complete when every open question has an owner or is explicitly parked.

Refresh the pack when a ticket contradicts it. Update the row and its date rather than appending a
correction further down.
