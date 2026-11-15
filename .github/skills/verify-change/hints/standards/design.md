# Design, structure and smell standards

Language-neutral — translate each item into the idiom of the detected stack before judging it.

**Two binding rules:** (1) a documented repo standard beats anything here — suppress what the repo deliberately endorses; (2) never report what tooling already enforces.

Everything under Smells is a labelled judgement call ("possible Feature Envy"), never a hard violation.

## Design

- **Single responsibility** — each module changes for one reason. Name the reasons if there's more than one.
- **Open/closed and dependency inversion** applied where variation actually exists; not speculatively.
- **Interface segregation** — callers don't depend on methods they never call.
- **Deep modules** — simple interface over substantial implementation. A wide interface hiding almost nothing is a design finding.
- **Coupling and cohesion** — did this change add a dependency edge that shouldn't exist? Does it pull unrelated things into one unit?
- **Information hiding** — internals not exposed through return types, leaked mutable collections, or public fields.
- **Layering respected** — no domain logic in controllers/handlers, no persistence concerns in domain types, no upward dependency from a lower layer.
- **Business logic testable without I/O** — if the only way to test it is to stand up a database, the seam is in the wrong place.
- **Boundaries validate** — trust nothing crossing a process, network, or user boundary; validate at the edge and use types to keep it validated inside.
- **Naming reveals intent** — a name that needs a comment to be understood is the finding.
- **Comments explain why, not what.** Stale comments, commented-out code, and unexplained TODOs without an owner or issue are findings.
- **Consistency with surroundings** — a change that invents a second way to do something the codebase already does needs a stated reason.
- **YAGNI, checked by grep** — before recommending that something be "implemented properly", search for callers. Unused code should be deleted, not completed. An interface with one implementation, a config knob nobody sets, and a hook nothing calls are all findings against the code, not gaps to fill.

## Structure

Judged against the structure map, not against the diff alone. Language-neutral: "package" means Java package, Python module, Go package, TS directory, Terraform module, or whatever the stack calls its unit of grouping.

- **One organising principle, applied consistently.** Package **by feature** (`orders/`, `billing/`) or **by layer** (`controller/`, `service/`, `repository/`) — either is defensible; *both at once* is the finding. A repo that is by-layer at the top and by-feature three levels down has no navigable structure.
- **Is this the unit that should own the change?** A new file dropped into a directory whose other contents it doesn't resemble is misplaced. Say where it belongs.
- **Dependency direction between units.** Grep the imports across each boundary the layout implies. A cycle between packages, or a lower layer importing an upper one, is a real finding — cite the import line.
- **Change locality.** One logical change touching many units means the boundaries don't match how the system actually changes (Shotgun Surgery at the structural level). One unit edited for several unrelated reasons means it's doing too much.
- **Tests mirror source.** A test whose location gives no clue what it covers, or a source directory with no corresponding tests anywhere, is a structural gap.
- **Depth and naming.** Directories nested far deeper than the project's norm, single-file directories that exist only to nest, `util`/`common`/`misc`/`helpers` buckets that accrete unrelated code, plural/singular and casing inconsistency between sibling directories.
- **Nothing important lives at the root by accident.** Source files, scripts, or config stranded at the top level while their peers are organised below.
- **Web-root exposure.** When the repo is served directly, anything reachable over HTTP that shouldn't be: documentation, dotfiles, source, build artefacts, backups, `.git`. This is a security finding as much as a structural one — say so.
- **Generated, vendored, and build output** are separated from hand-written source and excluded from version control unless there's a stated reason.
- **A move is not free.** Relocating a file changes how every path *inside* it resolves — stylesheet `url()`, relative imports, resource loading, and anything that hardcoded the old location. After any move, the reference graph is the thing to check, not the file's contents.
- **Config and secrets placement** — config beside the unit it configures or centralised deliberately, never both; nothing sensitive in a directory that ships.

## Smells

Judgement calls, each *what it is* → *how to fix*:

- **Mysterious Name** — name doesn't reveal what it does or holds. → rename; if no honest name comes, the design is murky.
- **Duplicated Code** — the same logic shape in more than one hunk or file. → extract, call from both.
- **Long Function / Long Parameter List** — too many things or too many inputs to hold in the head at once. → extract, or bundle the params into a type.
- **Feature Envy** — a method reaches into another object's data more than its own. → move it onto the data it envies.
- **Data Clumps** — the same few fields keep travelling together. → a type wants to be born.
- **Primitive Obsession** — a string or int standing in for a domain concept. → give the concept its own small type.
- **Repeated Switches** — the same `switch`/`if`-cascade on the same type recurs. → polymorphism, or one shared map.
- **Shotgun Surgery** — one logical change forces scattered edits across many files. → gather what changes together.
- **Divergent Change** — one module edited for several unrelated reasons. → split it.
- **Speculative Generality** — abstraction, params, or hooks for needs the spec doesn't have. → delete; inline until a real need shows.
- **Message Chains** — long `a.b().c().d()` navigation. → hide the walk behind one method.
- **Middle Man** — a class or function that mostly delegates onward. → cut it, call the real target.
- **Refused Bequest** — a subclass that ignores most of what it inherits. → composition instead.
- **Temporary Field / Mutable Flag** — a field only valid during part of the lifecycle. → extract the transient state into its own object.

