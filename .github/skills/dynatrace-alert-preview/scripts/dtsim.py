#!/usr/bin/env python3
"""Approximate Dynatrace OpenPipeline Davis-event processors against OTLP JSON (fileexporter NDJSON).
usage: python3 dtsim.py rules.json logs.json"""
import json, re, sys

def val(v):  # OTLP JSON AnyValue -> python
    if not v: return None
    k, x = next(iter(v.items()))
    if k == "intValue": return int(x)
    if k == "arrayValue": return [val(i) for i in x.get("values", [])]
    if k == "kvlistValue": return {i["key"]: val(i.get("value")) for i in x.get("values", [])}
    return x  # stringValue/boolValue/doubleValue/bytesValue

def records(path):
    for line in open(path):
        if not line.strip(): continue
        for rl in json.loads(line).get("resourceLogs", []):
            res = {a["key"]: val(a.get("value")) for a in rl.get("resource", {}).get("attributes", [])}
            for sl in rl.get("scopeLogs", []):
                scope = {a["key"]: val(a.get("value")) for a in sl.get("scope", {}).get("attributes", [])}
                for lr in sl.get("logRecords", []):
                    r = {**res, **scope, **{a["key"]: val(a.get("value")) for a in lr.get("attributes", [])}}
                    b = val(lr.get("body"))
                    r["content"] = b if isinstance(b, str) else json.dumps(b) if b is not None else ""
                    r["loglevel"] = lr.get("severityText") or str(lr.get("severityNumber", "NONE"))
                    r["timestamp"] = int(lr.get("timeUnixNano") or lr.get("observedTimeUnixNano") or 0)
                    if lr.get("traceId"): r["trace_id"] = lr["traceId"]
                    if lr.get("spanId"): r["span_id"] = lr["spanId"]
                    yield r

def glob(p, anchored):  # '*' wildcard, ASCII case-insensitive
    rx = ".*".join(re.escape(s) for s in p.split("*"))
    return re.compile(f"^{rx}$" if anchored else rx, re.I | re.S)

def matches_value(v, p):
    vs = v if isinstance(v, list) else [v]
    return any(x is not None and glob(p, True).match(str(x)) for x in vs)

def matches_phrase(v, p):
    core = glob(p.strip("*"), False).pattern
    left = "" if p.startswith("*") else r"(?<![A-Za-z0-9_])"
    right = "" if p.endswith("*") else r"(?![A-Za-z0-9_])"
    rx = re.compile(left + core + right, re.I | re.S)
    vs = v if isinstance(v, list) else [v]
    return any(x is not None and rx.search(str(x)) for x in vs)

CALL = re.compile(r'(matchesValue|matchesPhrase)\(\s*([\w.\[\]]+)\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)')
def matcher(expr, r):  # supports only: call (and call)*
    parts = re.split(r"\s+and\s+", expr.strip())
    for p in parts:
        m = CALL.fullmatch(p.strip())
        if not m: sys.exit(f"unsupported matcher fragment: {p!r}")
        fn, field, lit = m.groups()
        f = matches_value if fn == "matchesValue" else matches_phrase
        if not f(r.get(field.strip("`")), lit): return False
    return True

def render(t, r):  # {field} / {dims:field}; missing -> left literal (as observed on tenant)
    def sub(m):
        v = r.get(m.group(2))
        return m.group(0) if v is None else (v if isinstance(v, str) else json.dumps(v))
    return re.sub(r"\{(dims:)?([\w.\-]+)\}", sub, t)

def events(rules, r):
    for rule in rules:
        if matcher(rule["matcher"], r):
            ev = {k: render(v, r) for k, v in rule["properties"].items()}
            unresolved = re.findall(r"\{(?:dims:)?[\w.\-]+\}", json.dumps(ev))
            yield {"rule": rule["id"], "event": ev, "unresolved": unresolved, "trace_id": r.get("trace_id")}

if __name__ == "__main__":
    rules, fired = json.load(open(sys.argv[1])), 0
    for r in records(sys.argv[2]):
        for e in events(rules, r):
            fired += 1
            print(json.dumps(e))
    print(f"# {fired} event(s)", file=sys.stderr)
