#!/usr/bin/env python3
"""Render report.html from captured OTLP logs and dtsim rules.
usage: report.py <out-dir>
Reads otlp-logs.json, rules.json, rules-source.json and optional scenarios.tsv
(label<TAB>needle<TAB>expected error names comma-separated, or none)."""
import json
import os
import sys
import urllib.parse
from datetime import datetime
from html import escape
from pathlib import Path

sys.dont_write_bytecode = True  # keep __pycache__ out of the skill dir
sys.path.insert(0, str(Path(__file__).parent))
import dtsim  # noqa: E402

GRAFANA = os.environ.get("GRAFANA_URL", "http://localhost:3000")
EMAIL_ENV = os.environ.get("EMAIL_ENV", "stg")
TENANT_NAME = os.environ.get("TENANT_NAME", "<tenant name>")
# Attributes shown inline on each log line, e.g. KEY_ATTRS=orderId,phase,correlationId
KEY_ATTRS = [a.strip() for a in os.environ.get("KEY_ATTRS", "correlationId").split(",") if a.strip()]
NOISE = ("code.", "thread.", "exception.stacktrace", "telemetry.", "process.", "os.", "host.")


def load_scenarios(path):
    if not path.exists():
        return []
    rows = []
    for line in path.read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("\t") + ["", ""]
        expect = parts[2].strip()
        rows.append({"label": parts[0], "needle": parts[1],
                     "expect": None if not expect else set() if expect == "none" else {e.strip() for e in expect.split(",")}})
    return rows


def explore(datasource, query):
    key = "expr" if datasource == "loki" else "query"
    q = {"refId": "A", "datasource": {"type": datasource, "uid": datasource}, key: query}
    if datasource == "tempo":
        q["queryType"] = "traceql"
    panes = {"a": {"datasource": datasource, "queries": [q], "range": {"from": "now-24h", "to": "now"}}}
    return f"{GRAFANA}/explore?schemaVersion=1&orgId=1&panes={urllib.parse.quote(json.dumps(panes))}"


def group_logs(out, rules):
    groups = {}
    for r in dtsim.records(str(out / "otlp-logs.json")):
        key = r.get("trace_id") or f"no-trace-{len(groups)}"
        g = groups.setdefault(key, {"traces": [r["trace_id"]] if r.get("trace_id") else [], "logs": [], "events": []})
        g["logs"].append(r)
        g["events"].extend(dtsim.events(rules, r))
    for g in groups.values():
        g["logs"].sort(key=lambda r: r["timestamp"])
    return sorted(groups.values(), key=lambda g: g["logs"][0]["timestamp"])


def contains(g, needle):
    return any(needle in str(v) for r in g["logs"] for v in r.values())


def verdict(g, scenario):
    fired = {e["rule"].split(".", 1)[1] for e in g["events"]}
    chips = []
    if scenario and scenario["expect"] is not None:
        ok = fired == scenario["expect"]
        want = ", ".join(sorted(scenario["expect"])) or "no alert"
        chips.append(("pass", f"PASS: expected {want}") if ok else ("fail", f"FAIL: expected {want}"))
    elif scenario:
        chips.append(("review", "REVIEW: no expectation given"))
    if any(e["unresolved"] for e in g["events"]):
        chips.append(("warn", "unresolved placeholder"))
    if any(r["loglevel"] == "ERROR" for r in g["logs"]) and not g["events"]:
        chips.append(("warn", "ERROR logged, no alert"))
    return chips


def ts(nanos):
    return datetime.fromtimestamp(nanos / 1e9).strftime("%H:%M:%S.%f")[:-3] if nanos else "-"


def render_event(e):
    ev = e["event"]
    rows = "".join(
        f'<tr><th>{escape(k)}</th><td class="{"bad" if v in e["unresolved"] else ""}">{escape(v)}</td></tr>'
        for k, v in ev.items() if not k.startswith("event."))
    return (f'<div class="event"><div class="ename">{escape(ev.get("event.name", e["rule"]))}'
            f' <span class="etype">{escape(ev.get("event.type", ""))}</span></div>'
            f'<div class="edesc">{escape(ev.get("event.description", ""))}</div>'
            f'<table>{rows or "<tr><td>no record fields</td></tr>"}</table></div>')


def render_email(e, email):
    if not email:
        return ""
    ev = e["event"]
    env_long = email["environment_long"].get(EMAIL_ENV, EMAIL_ENV)
    subject = (email["subject"].replace("${var.project_namespace}", email["project_namespace"])
               .replace("${var.environment_long}", env_long))
    service = ev.get("event.name", "").split(" - ")[0]
    ordered = {k: ev[k] for k in ("event.name", "event.type") if k in ev} | {
        k: v for k, v in ev.items() if not k.startswith("event.")}
    lines = "".join(
        f'<div class="{"bad" if v in e["unresolved"] else ""}">{escape(k)}: {escape(v)}</div>'
        for k, v in ordered.items())
    body_note = "" if email["body"] == "{ProblemDetailsHTML}" else (
        f'<div class="chip warn">body template is now {escape(email["body"])}; preview layout may be wrong</div>')
    return (f'<details class="email" open><summary>Email after {email["delay_minutes"]} min if the problem is still open</summary>'
            f'{body_note}<div class="mail"><div class="mhead"><b>Subject:</b> {escape(subject)}</div>'
            f'<div class="mtitle">OPEN Custom Alert P-XXXXXXXXXX in environment {escape(TENANT_NAME)}</div>'
            f'<div>Impacted entity: Unified service {escape(service)} - ()</div>'
            f'<div class="ename">{escape(ev.get("event.name", ""))}</div>'
            f'<div class="edesc">{escape(ev.get("event.description", ""))}</div>{lines}'
            f'<div class="muted">Root cause … · Open in Browser</div></div>'
            f'<div class="muted small">Inferred: custom property lines (e.g. orderId) render like event.type; '
            f'check one real email from your tenant. Davis may merge repeat events into one problem, so one email can cover several.</div></details>')


def render_log(r):
    attrs = {k: v for k, v in r.items() if k not in ("content", "loglevel", "timestamp") and not k.startswith(NOISE)}
    keys = " ".join(f'<span class="kv">{escape(k)}={escape(str(attrs[k]))}</span>' for k in KEY_ATTRS if k in attrs)
    return (f'<details class="log {escape(r["loglevel"].lower())}"><summary><span class="t">{ts(r["timestamp"])}</span>'
            f'<span class="lvl">{escape(r["loglevel"])}</span><code>{escape(r["content"][:220])}</code> {keys}</summary>'
            f'<pre>{escape(r["content"])}\n\n{escape(json.dumps(attrs, indent=1, default=str))}</pre></details>')


def render_card(title, g, chips, email):
    links = ""
    for n, trace in enumerate(g["traces"] if g else [], 1):
        svc = g["logs"][0].get("service.name", "unknown_service")
        logql = '{service_name="%s"} | trace_id="%s"' % (svc, trace)
        suffix = f" {n}" if len(g["traces"]) > 1 else ""
        links += (f'<a href="{escape(explore("loki", logql))}">Logs{suffix}</a>'
                  f' <a href="{escape(explore("tempo", trace))}">Trace{suffix}</a>')
    chip_html = "".join(f'<span class="chip {c}">{escape(t)}</span>' for c, t in chips)
    body = '<p class="muted">No logs captured for this scenario.</p>'
    if g:
        alerts = "".join(render_event(e) + render_email(e, email) for e in g["events"]) or '<p class="muted">No Davis event, no email.</p>'
        body = (f'<h4>Alert Dynatrace would raise</h4>{alerts}'
                f'<h4>Logs ({len(g["logs"])})</h4>{"".join(render_log(r) for r in g["logs"])}')
    return f'<section class="card"><header><h3>{escape(title)}</h3>{chip_html}<span class="links">{links}</span></header>{body}</section>'


def main(out):
    out = Path(out)
    rules = json.loads((out / "rules.json").read_text())
    source = json.loads((out / "rules-source.json").read_text())
    scenarios = load_scenarios(out / "scenarios.tsv")
    email = source["email"]
    groups = group_logs(out, rules)

    cards, shown = [], set()
    for s in scenarios:
        # A scenario can span traces, e.g. a file upload and the async job it starts.
        hits = [g for g in groups if id(g) not in shown and contains(g, s["needle"])]
        if not hits:
            cards.append(("fail", render_card(s["label"], None, [("fail", "FAIL: no logs captured")], email)))
            continue
        shown.update(id(g) for g in hits)
        merged = {"traces": [t for g in hits for t in g["traces"]],
                  "logs": sorted((r for g in hits for r in g["logs"]), key=lambda r: r["timestamp"]),
                  "events": [e for g in hits for e in g["events"]]}
        chips = verdict(merged, s)
        cards.append((chips[0][0] if chips else "", render_card(s["label"], merged, chips, email)))
    for g in groups:
        if id(g) in shown or not (g["events"] or any(r["loglevel"] in ("ERROR", "WARN") for r in g["logs"])):
            continue
        first = next((r for r in g["logs"] if r["loglevel"] in ("ERROR", "WARN")), g["logs"][0])
        cards.append(("", render_card(f"Unlabelled: {first['content'][:80]}", g, verdict(g, None), email)))

    fired = {}
    for g in groups:
        for e in g["events"]:
            fired[e["rule"]] = fired.get(e["rule"], 0) + 1
    coverage = "".join(
        f'<tr class="{"" if fired.get(r["id"]) else "muted"}"><td>{escape(r["id"])}</td><td>{fired.get(r["id"], 0)}</td></tr>'
        for r in rules)
    verdicts = [c for c, _ in cards]
    src = f'{escape(source["ref"])} @ {escape(source["sha"][:8])}'
    if source.get("url"):
        src = f'<a href="{escape(source["url"])}">PR {escape(source["ref"])}</a> ({escape(source.get("state", ""))}) {escape(source.get("title", ""))} @ {escape(source["sha"][:8])}'

    html = f"""<!doctype html><html><head><meta charset="utf-8"><title>Local alert preview</title><style>
body{{font:14px/1.45 -apple-system,Segoe UI,sans-serif;margin:0;background:#f4f5f7;color:#1b1d21}}
main{{max-width:1100px;margin:0 auto;padding:24px}} h1{{margin:0 0 4px}} h3{{margin:0;font-size:16px}} h4{{margin:14px 0 6px;font-size:12px;text-transform:uppercase;color:#6b7280}}
.summary{{display:flex;gap:12px;margin:16px 0}} .stat{{background:#fff;border-radius:8px;padding:10px 16px;min-width:110px}} .stat b{{display:block;font-size:22px}}
.card{{background:#fff;border-radius:10px;padding:16px;margin:14px 0;box-shadow:0 1px 2px #0001;min-width:0}}
.card header{{display:flex;flex-wrap:wrap;gap:8px;align-items:center}} .links{{margin-left:auto}} .links a{{margin-left:10px}}
.chip{{border-radius:99px;padding:2px 10px;font-size:12px;font-weight:600}} .pass{{background:#d1fae5;color:#065f46}} .fail{{background:#fee2e2;color:#991b1b}} .warn{{background:#fef3c7;color:#92400e}} .review{{background:#e0e7ff;color:#3730a3}}
.event{{border-left:4px solid #dc2626;background:#fff7f7;padding:8px 12px;margin:6px 0;border-radius:4px}} .ename{{font-weight:600}} .etype{{font-size:11px;color:#991b1b;margin-left:6px}} .edesc{{color:#4b5563;margin:4px 0}}
table{{border-collapse:collapse;width:100%}} th,td{{text-align:left;padding:3px 8px;border-bottom:1px solid #eee;vertical-align:top;overflow-wrap:anywhere}} th{{width:180px;color:#4b5563;font-weight:500}}
td.bad{{background:#fee2e2;color:#991b1b;font-weight:600}} .muted{{color:#9ca3af}}
.log summary{{cursor:pointer;padding:3px 0;overflow-wrap:anywhere}} .log pre{{background:#f9fafb;padding:8px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px}}
.t{{color:#6b7280;margin-right:8px;font-family:ui-monospace,monospace}} .lvl{{display:inline-block;width:48px;font-weight:600}} .error .lvl{{color:#dc2626}} .warn .lvl{{color:#d97706}}
.email{{margin:4px 0 10px 16px}} .email summary{{cursor:pointer;color:#4b5563;font-size:12px}} .small{{font-size:11px}}
.mail{{border:1px solid #d1d5db;border-radius:6px;padding:10px 14px;margin:6px 0;font-family:Arial,sans-serif;font-size:13px;background:#fff;overflow-wrap:anywhere}}
.mail .mhead{{border-bottom:1px solid #e5e7eb;padding-bottom:6px;margin-bottom:6px}} .mail .mtitle{{font-size:15px;font-weight:700;color:#b91c1c;margin-bottom:4px}} .mail .bad{{background:#fee2e2;color:#991b1b;font-weight:600}}
.kv{{font-size:11px;background:#eef2ff;border-radius:4px;padding:1px 5px;margin-left:4px}} code{{font-size:12px}}
</style></head><body><main>
<h1>Local alert preview</h1>
<div class="muted">Rules: {src} · Generated {datetime.now():%Y-%m-%d %H:%M} · Approximation of Davis log-event processors: no problem merging, no dt.* enrichment, dashboards not covered. Emails for {escape(EMAIL_ENV)}.</div>
<div class="summary"><div class="stat"><b>{verdicts.count("pass")}</b>pass</div><div class="stat"><b>{verdicts.count("fail")}</b>fail</div>
<div class="stat"><b>{sum(fired.values())}</b>alerts</div><div class="stat"><b>{sum(1 for g in groups for e in g["events"] if e["unresolved"])}</b>unresolved</div></div>
{"".join(c for _, c in cards) or '<p class="muted">No error, warning or labelled logs captured.</p>'}
<section class="card"><h3>Rule coverage</h3><table><tr><th>Rule</th><th>Fired</th></tr>{coverage}</table></section>
</main></body></html>"""
    (out / "report.html").write_text(html)
    print(out / "report.html")
    sys.exit(1 if "fail" in verdicts else 0)


if __name__ == "__main__":
    main(sys.argv[1])
