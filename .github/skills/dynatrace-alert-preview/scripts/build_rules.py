#!/usr/bin/env python3
"""Build dtsim rules from the Dynatrace Terraform rules repo at main or a PR head.
usage: build_rules.py <rules-repo> <main|PR-number> <out-dir>
Writes rules.json and rules-source.json. Mirrors the davis processor in RULES_TEMPLATE
(default modules/shared/dynatrace/main.tf); alert lists live in <template dir>/alerts/<service>.json."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path, PurePosixPath

MAIN_TF = os.environ.get("RULES_TEMPLATE", "modules/shared/dynatrace/main.tf")
ALERTS = str(PurePosixPath(MAIN_TF).parent / "alerts")
VARS_TF = str(PurePosixPath(MAIN_TF).parent / "variables.tf")
ENVS_TF = "envs/main.tf"
# If these lines change in the template, the rules below no longer match what Dynatrace runs.
# The second is only needed once an alert declares record_fields.
TEMPLATE_LINES = [
    'matcher     = "matchesValue(service.name, \\"${processor.value["service_name"]}\\") '
    'and matchesPhrase(content, \\"${processor.value["error_name"]}\\")"',
    'value = "{${property.value}}"',
]


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True, text=True).stdout


def show(repo, sha, path):
    r = subprocess.run(["git", "-C", repo, "show", f"{sha}:{path}"], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def first(pattern, text):
    m = re.search(pattern, text, re.S)
    return m.group(1) if m else None


def email_settings(repo, sha, main_tf):
    """Email notification settings, or None when the repo does not define them this way."""
    vars_tf, envs_tf = show(repo, sha, VARS_TF), show(repo, sha, ENVS_TF)
    email = {
        "subject": first(r'alerting_profile_engineering_subject\s*=\s*"(.*?)"\n', main_tf),
        "body": first(r'resource "dynatrace_email_notification".*?body\s*=\s*"(.*?)"', main_tf),
        "delay_minutes": first(r'variable "alerting_profile_engineering_delay".*?default\s*=\s*(\d+)', vars_tf),
        "project_namespace": first(r'project_id\s*=\s*"(.*?)"', envs_tf) or "",
        "environment_long": dict(re.findall(r'(\w+)\s*=\s*"(Staging|Production)"', envs_tf)),
    }
    missing = [k for k in ("subject", "body", "delay_minutes") if email[k] is None]
    if missing:
        print(f"no email preview: cannot find {missing} in {MAIN_TF} / {VARS_TF}", file=sys.stderr)
        return None
    email["delay_minutes"] = int(email["delay_minutes"])
    return email


def main(repo, ref, out):
    fetch_ref = "main" if ref == "main" else f"pull/{int(ref)}/head"
    git(repo, "fetch", "-q", "origin", fetch_ref)
    sha = git(repo, "rev-parse", "FETCH_HEAD").strip()

    rules, uses_record_fields = [], False
    for path in git(repo, "ls-tree", "--name-only", sha, f"{ALERTS}/").split():
        service = Path(path).stem
        for alert in json.loads(git(repo, "show", f"{sha}:{path}")):
            name = alert["error_name"]
            props = {
                "event.type": "CUSTOM_ALERT",
                "event.name": f"{service} - {name}",
                "event.description": alert["description"],
            }
            props.update({f: "{" + f + "}" for f in alert.get("record_fields", [])})
            uses_record_fields |= bool(alert.get("record_fields"))
            rules.append({
                "id": f"{service}.{name}",
                "matcher": f'matchesValue(service.name, "{service}") and matchesPhrase(content, "{name}")',
                "properties": props,
            })

    main_tf = git(repo, "show", f"{sha}:{MAIN_TF}")
    needed = TEMPLATE_LINES if uses_record_fields else TEMPLATE_LINES[:1]
    missing = [line for line in needed if line not in main_tf]
    if missing:
        sys.exit(f"{MAIN_TF} davis template changed at {sha[:8]}; update build_rules.py. Missing: {missing}")

    source = {"ref": ref, "sha": sha, "email": email_settings(repo, sha, main_tf)}
    if ref != "main":
        pr = subprocess.run(["gh", "pr", "view", ref, "--json", "title,state,url"],
                            cwd=repo, capture_output=True, text=True)
        if pr.returncode == 0:
            source.update(json.loads(pr.stdout))
    out = Path(out)
    (out / "rules.json").write_text(json.dumps(rules, indent=1))
    (out / "rules-source.json").write_text(json.dumps(source, indent=1))
    print(f"{len(rules)} rules from {ref} @ {sha[:8]}", file=sys.stderr)


if __name__ == "__main__":
    main(*sys.argv[1:4])
