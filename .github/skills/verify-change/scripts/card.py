"""Print the result card: a to-do list (fix, check by hand, decide) and a coverage list, from one quick report
or several full-mode lane reports.

    card.py [--report <merged report>] <report>...

The card is built only from the report files, so it has the same shape on every run and every host.
In full mode each section comes from the lane that owns it (A claims; B sweep, companion changes, related
repos, operability; C approach, unnecessary code, decisions). Defects, suspicions and manual checks come
from every lane, as do scope notes and convention divergences (shown under DECIDE, never FIX); the same
finding from several lanes is listed once.
"""
import os
import re
import sys

ORDER = {"VERIFIED": 0, "GAPS": 1, "NOT VERIFIED": 2}
HEADLINE = {"VERIFIED": "✅ **Ready to merge.**", "GAPS": "⚠️ **Not proven yet.**", "NOT VERIFIED": "❌ **Do not merge.**"}
FULL = 320  # Report fields are short STE; this only stops a runaway field, it never cuts a normal one.
SEV = {"Blocker": 0, "Major": 1, "Minor": 2, "Missing": 3}
OWNER = {"claims": "A", "change": "A", "approach": "C", "unnecessary": "C", "decisions": "C", "missing companion": "B",
         "breaking-point sweep": "B", "related repos": "B", "operability": "B"}
# Reports mark problem rows with ❌/⚠️; older reports are caught by a defect reference or an explicit word.
PROBLEM = re.compile(r"^\s*(❌|⚠️|⚠)|\bgap\b|\bD\d+\b|\bviolat|\bdeviat|\bdeparts|\bbroken\b", re.I)
MAX_CHECKS = MAX_DECIDE = 5


def clip(text, n=140):
    text = re.sub(r"\s+", " ", re.sub(r"\*\*", "", text)).strip()
    return text if len(text) <= n else text[: n - 1].rstrip(" ,;:") + "…"


def empty(body):
    t = body.strip().lower()
    return not t or t.startswith(("none", "(lane", "n/a"))


def read(path):
    rep = {"path": path, "lane": None, "verdict": None, "sections": {}, "meta": {}}
    try:
        text = open(path, encoding="utf-8").read()
    except OSError:
        return rep
    m = re.search(r"^LANE:\s*([A-Z])", text, re.M)
    rep["lane"] = m.group(1) if m else None
    m = re.search(r"verdict:?\**:?\s*\**\s*(NOT VERIFIED|GAPS|VERIFIED)", text, re.I)
    rep["verdict"] = m.group(1).upper() if m else None
    m = re.search(r"^# Verification:\s*(.+?)\s+vs\s+(\S+)", text, re.M)
    if m:
        rep["meta"]["target"], rep["meta"]["base"] = m.group(1), m.group(2)
    m = re.search(r"^Instructions:\s*(.+)$", text, re.M)
    if m and not m.group(1).lower().startswith("none"):
        rep["meta"]["instructions"] = m.group(1).strip()
    m = re.search(r"Model:\s*([^·\n]+?)\s*·\s*Time:\s*(\S+)", text)
    if m:
        rep["meta"]["model"], rep["meta"]["time"] = m.group(1), m.group(2)
    head = None
    for line in text.splitlines():
        h = re.match(r"^## (.+)$", line)
        if h:
            head = h.group(1).strip()
            rep["sections"][head] = []
        elif head:
            rep["sections"][head].append(line)
    return rep


def section(rep, prefix):
    for name, lines in rep["sections"].items():
        if name.lower().startswith(prefix):
            return name, "\n".join(lines)
    return None, ""


def owned(reps, prefix):
    """The section from its owning lane, else from the first report that filled it in."""
    owner = OWNER.get(prefix)
    for r in [r for r in reps if owner and r["lane"] == owner] + reps:
        name, body = section(r, prefix)
        if name and not body.strip().lower().startswith("(lane") and "(lane" not in name and (
                r["lane"] == owner or not empty(body)):
            return name, body
    return None, ""


def rows(body):
    out = [[c.strip() for c in line.strip().strip("|").split("|")]
           for line in body.splitlines()
           if line.startswith("|") and not re.match(r"^\|[\s|:-]+\|?$", line)]
    return out[1:]


def bullets(body):
    items = []
    for line in body.splitlines():
        if re.match(r"^\s{0,1}([-*]|\d+\.)\s+", line):
            items.append(re.sub(r"^\s*([-*]|\d+\.)\s+", "", line))
        elif items and line.startswith("   ") and line.strip():
            items[-1] += " " + line.strip()
    return [i for i in items if not empty(i)]


STOP = {"that", "this", "with", "from", "without", "confirm", "check", "verify", "after", "before", "their",
        "there", "which", "would", "should", "could", "were", "have", "been", "into", "does", "user", "local"}


def words(text):
    return {w[:6] for w in re.findall(r"[a-z0-9]+", text.lower()) if len(w) > 3 and w not in STOP}


def dedupe(items):
    """Drop an item when most of its key words already appear in a kept one (lanes repeat each other)."""
    kept = []
    for it in items:
        w = words(it)
        if not any(len(w & words(k)) / max(1, min(len(w), len(words(k)))) >= 0.3 for k in kept):
            kept.append(it)
    return kept


def defects(rep):
    _, body = section(rep, "defects")
    found, cur = [], None
    for line in body.splitlines():
        h = re.match(r"^###\s+(?:D\d+[:.]?\s+)?(.+?)\s+[—–-]+\s+(Blocker|Major|Minor)\s*$", line)
        if h:
            cur = {"title": h.group(1).strip(), "sev": h.group(2), "lanes": [rep["lane"] or ""], "where": "",
                   "fix": "", "surface": "", "impact": "", "proof": "", "why": "", "size": ""}
            found.append(cur)
        elif cur:
            f = re.match(r"^- (Where|Smallest fix|Surface|Impact|Proof|Why \w+|Fix size):\s*(.+)$", line)
            if f:
                key = {"Where": "where", "Smallest fix": "fix", "Surface": "surface", "Impact": "impact",
                       "Proof": "proof", "Fix size": "size"}.get(f.group(1), "why")
                cur[key] = f.group(2)
    return found


def locus(where):
    m = re.search(r"`([^`]+?)(?::(\d+)(?:-(\d+))?)?`", where)
    if not m:
        return None
    lo = int(m.group(2)) if m.group(2) else None
    return os.path.basename(m.group(1)), lo, int(m.group(3) or lo or 0)


def short_where(where):
    loc = locus(where)
    if not loc:
        return ""
    return f"`{loc[0]}:{loc[1]}`" if loc[1] else f"`{loc[0]}`"


def same(a, b):
    la, lb = locus(a["where"]), locus(b["where"])
    if not la or not lb or la[0] != lb[0]:
        return False
    if la[1] is None or lb[1] is None:
        return True
    return la[1] <= lb[2] + 5 and lb[1] <= la[2] + 5


def loci(text):
    """The `file:line` references in an item; two items citing the same ones are the same finding."""
    return frozenset(re.findall(r"`([^`\s]+:\d+(?:-\d+)?)`", text))


def dedupe_by_loci(items):
    kept = []
    for it in items:
        if not loci(it) or loci(it) not in {loci(k) for k in kept}:
            kept.append(it)
    return kept


def first_sentence(text, n=90):
    return clip(re.split(r"(?<=[.;])\s", text.strip(), maxsplit=1)[0], n)


def main():
    args = sys.argv[1:]
    full_report = None
    if args[:1] == ["--report"]:
        full_report, args = args[1], args[2:]
    reps = [read(p) for p in args]
    lanes = [r for r in reps if r["lane"]]
    verdict = max((r["verdict"] or "GAPS" for r in reps), key=ORDER.get, default="GAPS")
    missing = [r["path"] for r in reps if not r["sections"]]

    # Claims (lane A)
    _, claims_body = owned(reps, "claims")
    claims = [c for c in rows(claims_body) if c and re.match(r"C\d+", c[0]) and len(c) > 2]
    grade = lambda c: re.match(r"[A-Z]*", c[2].upper()).group(0) if len(c) > 2 else ""
    n = {g: sum(1 for c in claims if grade(c) == g) for g in ("PROVEN", "SUPPORTED", "UNPROVEN", "REFUTED")}

    # FIX: defects from every lane, merged; then missing companion changes
    found = []
    for r in reps:
        for d in defects(r):
            twin = next((f for f in found if same(f, d)), None)
            if twin:
                twin["lanes"] += d["lanes"]
                twin["surface"] += " " + d["surface"]
                if SEV[d["sev"]] < SEV[twin["sev"]]:
                    twin["sev"] = d["sev"]
            else:
                found.append(d)
    found.sort(key=lambda d: SEV[d["sev"]])
    _, comp_body = owned(reps, "missing companion")
    for c in bullets(comp_body):
        found.append({"title": "Missing: " + clip(c.split(" — ")[0], 90), "sev": "Missing", "lanes": [],
                      "where": c, "fix": c.split(" — ", 1)[1] if " — " in c else "", "surface": "",
                      "impact": "", "proof": "", "why": "", "size": ""})

    # CHECK BY HAND: each unproven claim with the check that settles it, from every lane, deduplicated
    checks, seen = [], []
    for r in reps:
        own = {c[0]: c[1] for c in rows(section(r, "claims")[1]) if c and re.match(r"C\d+$", c[0]) and len(c) > 2}
        linked = set()
        for item in bullets(section(r, "unproven")[1]):
            m = re.match(r"\((C\d+)\)\s*(.+)$", item)
            cid, text = (m.group(1), m.group(2)) if m else ("", item)
            linked.add(cid)
            if any(dedupe([s_, text]) == [s_] for s_ in seen):
                continue
            seen.append(text)
            head = f"**{cid} not proven:** {clip(own[cid], FULL)}" if cid in own else ""
            body = clip(text, FULL) if m or "Expect:" in text else first_sentence(text, 160)
            checks.append(f"{head}\n   {body}" if head else body)
        for cid, claim in own.items():
            row = next(c for c in rows(section(r, "claims")[1]) if c[0] == cid)
            if (r is reps[0] or r["lane"] == "A") and grade(row) == "UNPROVEN" and cid not in linked \
                    and not any(dedupe([s_, claim]) == [s_] for s_ in seen):
                seen.append(claim)
                checks.append(f"**{cid} not proven:** {clip(claim, FULL)}\n   No check given. See the full report.")
    for r in reps:
        checks += ["Suspected: " + s for s in bullets(section(r, "suspected")[1])]
    timed_out = [clip(section(r, "time limit")[1], 120) for r in reps if not empty(section(r, "time limit")[1])]

    # DECIDE: false claims no defect explains, challenged decisions, approach doubts, unneeded code
    decide = []
    covered_ids = " ".join(d["surface"] + " " + d["title"] for d in found)
    for c in claims:
        if grade(c) == "REFUTED" and not re.search(rf"\b{c[0]}\b", covered_ids):
            decide.append(f"{c[0]} is false: {clip(c[1], FULL)} Fix the code, or the description.")
    appr_name, appr_body = owned(reps, "approach")
    appr = appr_name.split(":", 1)[1].strip() if appr_name and ":" in appr_name else ""
    appr_why = next((l.split(":", 1)[1] for l in appr_body.splitlines() if "verdict reasoning" in l.lower()), "")
    if appr and appr.lower() != "sound":
        decide.append(f"Approach is {appr}: {clip(appr_why, FULL)}")
    _, dec_body = owned(reps, "decisions")
    for d in rows(dec_body):
        if len(d) > 3 and not re.match(r"(holds|keep|ok|fine|agree|sound|—|-)", d[-1].lower()):
            decide.append(f"{clip(d[0], 70)}? {first_sentence(re.sub(r'^challenge:?\s*', '', d[-1], flags=re.I), 100)}")
    # Out-of-scope side effects (lane B) and new conventions that differ from siblings (lane C), from any lane
    scope = dedupe_by_loci([b for r in reps for b in bullets(section(r, "scope notes")[1])])
    diverge = dedupe_by_loci([b for r in reps for b in bullets(section(r, "convention divergence")[1])
                              if not re.search(r"—\s*Deliberate:", b)])
    for sn in scope:
        what, _, action = sn.partition("— Action:")
        decide.append(f"Out of scope: {clip(what, FULL)} → {action.strip() or 'mention in PR?'}")
    for dv in diverge:
        head, _, ask = dv.partition("— Ask:")
        decide.append(f"Differs from siblings: {clip(head.split('— Trade-off:')[0], FULL)} → {clip(ask, 160) or 'keep?'}")
    _, unn_body = owned(reps, "unnecessary")
    # "None found." followed by justification bullets means nothing is unneeded.
    unnecessary = [] if empty(unn_body) else bullets(unn_body)
    decide += [f"Remove? {clip(u, FULL)}" for u in unnecessary]

    # Headline
    plural = lambda k, w: f"{k} {w}{'' if k == 1 else 's'}"
    todo = [f"{plural(len(found), 'item')} to fix." if found else "",
            f"{plural(len(checks), 'check')} to do by hand." if checks else "",
            f"{plural(len(decide), 'decision')} for you." if decide else ""]
    todo = [t for t in todo if t] or (["No report to read."] if missing else ["Nothing to do."])
    out = [" ".join([HEADLINE[verdict]] + todo + (["⏱ The time limit stopped some checks."] if timed_out else []))]
    _, change = owned(reps, "change")
    if change.strip() and not empty(change):
        out.append(f"**Change:** {clip(change, FULL)}")
    for p in missing:
        out.append(f"⚠️ Report missing or unreadable, counted as GAPS: `{p}`")
    for r in reps:
        ins = r["meta"].get("instructions", "")
        if ins.lower().startswith("partly"):
            out.append(f"📝 Your instructions{' (lane ' + r['lane'] + ')' if r['lane'] else ''}: {clip(ins, 140)}")

    if found:
        out += ["", "**FIX**"]
        for i, d in enumerate(found, 1):
            by = f" · lanes {' '.join(sorted(set(d['lanes'])))}" if lanes and d["lanes"] else ""
            out.append(f"{i}. **{clip(d['title'], 120)}** ({d['sev']}{by})")
            if d["impact"]:
                for label, key in (("Impact", "impact"), ("Proof", "proof"), (f"Why {d['sev']}", "why")):
                    if d[key]:
                        out.append(f"   - {label}: {clip(d[key], FULL)}")
                where = short_where(d["where"]) + (f" · Fix size: {d['size']}" if d["size"] else "")
                if where.strip(" ·"):
                    out.append(f"   - Where: {where.strip(' ·')}")
                if d["fix"]:
                    out.append(f"   - Fix: {clip(d['fix'], FULL)}")
            else:  # report written before the Impact/Proof fields existed
                hint = " → ".join(x for x in (short_where(d["where"]), first_sentence(d["fix"], 160)) if x)
                if hint:
                    out.append(f"   {hint}")
    if checks:
        out += ["", "**CHECK BY HAND**"] + [f"{i}. {c}" for i, c in enumerate(checks[:MAX_CHECKS], 1)]
        if len(checks) > MAX_CHECKS:
            out.append(f"   …{len(checks) - MAX_CHECKS} more in the full report")
    if decide:
        out += ["", "**DECIDE**"] + [f"{i}. {d}" for i, d in enumerate(decide[:MAX_DECIDE], 1)]
        if len(decide) > MAX_DECIDE:
            out.append(f"   …{len(decide) - MAX_DECIDE} more in the full report")

    # COVERED
    cov = []
    if claims:
        parts = [f"{n['PROVEN']} of {len(claims)} claims proven"] + [f"{n[g]} {w}" for g, w in
                 (("SUPPORTED", "likely"), ("REFUTED", "false"), ("UNPROVEN", "not proven")) if n[g]]
        icon = "❌" if n["REFUTED"] else "⚠️" if n["UNPROVEN"] else "✅"
        cov.append((icon, "Does it work?", " · ".join(parts)))
    else:
        cov.append(("⚪", "Does it work?", "no claims stated"))

    _, sweep_body = owned(reps, "breaking-point sweep")
    sweep = [s for s in rows(sweep_body) if len(s) > 4]
    touched = [s for s in sweep if s[2].lower().startswith("y")]
    if touched:
        bad = [s for s in touched if PROBLEM.search(s[4])]
        names = ", ".join(s[1].lower() for s in bad[:3]) + (f" +{len(bad) - 3}" if len(bad) > 3 else "")
        txt = f"{len(touched)} areas checked" + (f" · problems in: {names}" if bad else ", none broke")
        txt += f" · {len(sweep) - len(touched)} not touched" if len(sweep) > len(touched) else ""
        cov.append(("⚠️" if bad else "✅", "What could break?", txt))
    else:
        cov.append(("⚪", "What could break?", "not checked"))

    if appr:
        icon = {"sound": "✅", "questionable": "⚠️"}.get(appr.lower(), "❌")
        cov.append((icon, "Right approach?", appr.capitalize() + (f". {first_sentence(appr_why, 200)}" if appr_why else "")))
    else:
        cov.append(("⚪", "Right approach?", "not assessed"))

    fit = [b for r in reps for b in bullets(section(r, "repo fit")[1])]
    bad = [b for b in fit if PROBLEM.search(b) and not re.match(r"\s*(✅|no\b|none\b)", b, re.I)]
    if fit or diverge:
        parts = [f"{len(bad)} deviation{'' if len(bad) == 1 else 's'}: {first_sentence(bad[0], 200)}"] if bad else []
        parts += [f"{len(diverge)} new convention{' differs' if len(diverge) == 1 else 's differ'} from similar code. See DECIDE."] if diverge else []
        txt = " · ".join(parts) or "rules and patterns followed"
        cov.append(("⚠️" if bad or diverge else "✅", "Fits the repo?", txt))
    else:
        cov.append(("⚪", "Fits the repo?", "not checked"))

    if scope:
        cov.append(("⚠️", "Side effects?", f"{len(scope)} caller{'' if len(scope) == 1 else 's'} outside the scope now {'gives' if len(scope) == 1 else 'give'} different output. See DECIDE."))
    elif any(section(r, "scope notes")[0] for r in reps):
        cov.append(("✅", "Side effects?", "none outside the stated scope"))

    unn_name, _ = owned(reps, "unnecessary")
    cov.append(("⚪", "Any extra code?", "not checked") if not unn_name else
               ("⚠️", "Any extra code?", f"{len(unnecessary)} unneeded part{'' if len(unnecessary) == 1 else 's'}. See DECIDE.") if unnecessary else
               ("✅", "Any extra code?", "none"))

    _, rel_body = owned(reps, "related repos")
    names = re.findall(r"^\s*-\s*`([^`]+)`", rel_body, re.M) or re.findall(r"Checked:\s*([^\n|]+)", rel_body)
    if names and not empty(names[0]):
        cov.append(("✅", "Other repos?", ", ".join(clip(x, 40) for x in names) + " checked"))
    else:
        cov.append(("⚪", "Other repos?", first_sentence(rel_body, 60) if rel_body.strip() else "none configured"))

    _, ops_body = owned(reps, "operability")
    ops = [o for o in rows(ops_body) if len(o) > 4]
    if ops:
        gaps = [o for o in ops if re.search(r"\*\*|\bD\d+\b|^\s*(❌|⚠️)", o[5] if len(o) > 5 else o[-1])]
        cov.append(("⚠️" if gaps else "✅", "Supportable?", f"{len(ops)} failure modes checked" +
                    (f" · {len(gaps)} hard to diagnose" if gaps else ", logs and alerts are enough")))
    else:
        cov.append(("⚪", "Supportable?", "logging and alerts not touched"))

    out += ["", "**COVERED**"] + [f"- {i} **{q}** {t}" for i, q, t in cov]

    ins_states = [r["meta"]["instructions"].lower() for r in reps if r["meta"].get("instructions")]
    meta = next((r["meta"] for r in reps if r["meta"]), {})
    mode = f"full, lanes {' '.join(r['lane'] for r in lanes)}" if lanes else "quick"
    times = ", ".join(r["meta"]["time"] for r in reps if r["meta"].get("time"))
    out += ["", f"<sub>`{meta.get('target', '?')[:12]}` vs `{meta.get('base', '?')[:12]}` · {mode}"
                + (f" · {meta['model']}" if meta.get("model") else "") + (f" · {times} min" if times else "")
                + (" · instructions followed" if ins_states and all(x.startswith("followed") for x in ins_states) else "")
                + f" · full report: `{full_report or reps[0]['path']}`</sub>"]
    print("\n".join(out))


main()
