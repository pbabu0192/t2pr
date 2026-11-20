#!/usr/bin/env python3
"""t2pr guard: a Copilot CLI preToolUse hook that enforces scripts/deny.txt and the approval gates.

Three answers: allow (exit 0, no output); ask (exit 0, permissionDecision "ask": Copilot asks the
owner before it runs the command); deny (exit 2).

It acts only in t2pr sessions: T2PR_SESSION=1, set by the launchers, read from the hook's own
environment or from a session marker on a parent process id. Outside t2pr it
allows everything.

Blocks, for the session's scope (T2PR_SCOPE: kickoff | prsum):
- every deny.txt pattern, also when wrapped: sh/bash -c '...', $(...), `...`, env/nohup/timeout/
  sudo/xargs prefixes, absolute paths (/usr/bin/git), git global options (git -C dir, git -c k=v);
- `gh api` writes (-X other than GET, -f/-F fields, --input, GraphQL mutations); in kickoff scope,
  PR thread replies, thread resolve/unresolve and PR/issue comments ask the owner instead;
- force pushes and branch deletes (git push --force, -f, +refspec, --delete, :branch, --mirror).

Asks the owner, in kickoff scope: every deny.txt `ask` line (commit, push, PR create, review, merge,
comment, Jira create/edit/transition), except `git commit` and `git push` in the data repo (T2PR_DATA_ROOT when it is not the
engine): those are allowed, because the owner approved the knowledge lines in the capture form.
- `git worktree add` unless approvals.implementation.approved is true, and `git worktree remove`
  unless approvals.teardown.approved is true, in $T2PR_TASK_DIR/status.yaml.

Input: the hook JSON on stdin (camelCase toolName/toolArgs or PascalCase tool_name/tool_input).
Deny: prints {"permissionDecision": "deny", "permissionDecisionReason": ...}, the reason on
stderr, and exits 2. Ask: the same JSON with "ask", exit 0. Allow: exits 0 with no output.
Must stay fast: a hook timeout fails open.
"""
import json
import os
import pathlib
import re
import shlex
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DENY_FILE = ROOT / "scripts" / "deny.txt"
KEYS = ("T2PR_SESSION", "T2PR_SCOPE", "T2PR_TASK_DIR", "T2PR_ENGINE_ROOT", "T2PR_DATA_ROOT")
SHELLS = {"sh", "bash", "zsh", "dash", "ksh"}
WRAPPERS = {"env", "nohup", "sudo", "command", "exec", "time", "nice", "timeout", "xargs", "stdbuf"}
ALLOWED_MUTATIONS = {"addPullRequestReviewThreadReply", "resolveReviewThread", "unresolveReviewThread"}
ALLOWED_REST_WRITES = (
    re.compile(r"^/?repos/[^/]+/[^/]+/pulls/\d+/comments/\d+/replies$"),
    re.compile(r"^/?repos/[^/]+/[^/]+/issues/\d+/comments$"),
)


# --- session detection ---------------------------------------------------------------------
# Hooks may not inherit the session's environment, and macOS hides other processes'
# environments. So the launcher also writes a marker file named by the Copilot process id
# (scripts/session-marker.sh), and the guard looks for a marker on each parent process id.

def marker_dir():
    base = os.environ.get("T2PR_STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"), "t2pr")
    return pathlib.Path(base) / "sessions"


def marker_env(pid):
    try:
        text = (marker_dir() / str(pid)).read_text()
    except OSError:
        return {}
    return dict(line.split("=", 1) for line in text.splitlines() if "=" in line)


def parent_of(pid):
    stat = pathlib.Path(f"/proc/{pid}/stat")
    if stat.exists():
        try:
            return int(stat.read_text().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return 0
    try:
        out = subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)],
                             capture_output=True, text=True, timeout=2).stdout
        return int(out.strip() or 0)
    except (OSError, subprocess.SubprocessError, ValueError):
        return 0


def session():
    env = {k: os.environ[k] for k in KEYS if k in os.environ}
    if env.get("T2PR_SESSION") == "1":
        return env
    if os.environ.get("T2PR_GUARD_NO_PARENTS") == "1":  # tests only: do not inherit a real session
        return env
    pid = os.getppid()
    for _ in range(12):
        if pid <= 1:
            break
        e = marker_env(pid)
        if e.get("T2PR_SESSION") == "1":
            return {k: e[k] for k in KEYS if k in e}
        pid = parent_of(pid)
    return {}


# --- command parsing -------------------------------------------------------------------------

def split_top(cmd, seps=None):
    """Split on unquoted ; & | && || and newlines. Returns the pieces and every $(...)/`...` body.
    With a list as seps, appends (operator before, operator after) for each returned piece."""
    parts, subs, cur, i, quote = [], [], "", 0, ""
    ops = []
    while i < len(cmd):
        c = cmd[i]
        if quote:
            if c == "\\" and quote == '"' and i + 1 < len(cmd):
                cur += cmd[i:i + 2]; i += 2; continue
            if c == quote:
                quote = ""
            elif quote == '"' and cmd.startswith("$(", i):
                j = matching_paren(cmd, i + 1)
                subs.append(cmd[i + 2:j]); cur += cmd[i:j + 1]; i = j + 1; continue
            cur += c; i += 1; continue
        if c in "'\"":
            quote = c; cur += c; i += 1; continue
        if c == "\\" and i + 1 < len(cmd):
            cur += cmd[i:i + 2]; i += 2; continue
        if cmd.startswith("$(", i):
            j = matching_paren(cmd, i + 1)
            subs.append(cmd[i + 2:j]); cur += cmd[i:j + 1]; i = j + 1; continue
        if c == "`":
            j = cmd.find("`", i + 1)
            j = len(cmd) if j < 0 else j
            subs.append(cmd[i + 1:j]); i = j + 1; continue
        if c in ";&|\n":
            op = cmd[i:i + 2] if cmd.startswith(("&&", "||"), i) else c
            parts.append(cur); ops.append(op); cur = ""; i += len(op); continue
        cur += c; i += 1
    parts.append(cur); ops.append("")
    kept, before = [], ""
    for part, after in zip(parts, ops):
        if part.strip():
            kept.append(part)
            if seps is not None:
                seps.append((before, after))
            before = after
        elif after:
            before = after
    return kept, subs


def matching_paren(s, open_idx):
    depth = 0
    for j in range(open_idx, len(s)):
        if s[j] == "(":
            depth += 1
        elif s[j] == ")":
            depth -= 1
            if depth == 0:
                return j
    return len(s)


def strip_wrappers(argv, assigned=None):
    while argv:
        head = os.path.basename(argv[0])
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0]):
            if assigned is not None:
                assigned.append(argv[0])
            argv = argv[1:]
        elif head in WRAPPERS:
            if assigned is not None and head == "env":
                assigned.append("env")
            argv = argv[1:]
            while argv and (argv[0].startswith("-") or re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", argv[0])
                            or (head == "timeout" and re.match(r"^\d", argv[0]))):
                takes_value = head in ("nice", "stdbuf") and argv[0] in ("-n",)
                argv = argv[2:] if takes_value else argv[1:]
        else:
            break
    return argv


GIT_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env"}
GIT_SAFE_OPTS = {"-C", "-c", "--no-pager", "--paginate", "-p", "-P", "--no-replace-objects",
                 "--literal-pathspecs", "--no-optional-locks"}


def chdir(cwd, target):
    """The folder after `cd target` from cwd; None when it cannot be known."""
    if cwd is None or target is None or "$" in target or "`" in target:
        return None
    path = pathlib.Path(os.path.expanduser(target))
    if not path.is_absolute():
        if not cwd:
            return None
        path = pathlib.Path(cwd) / path
    return str(path)


def normalise(argv, cwd):
    """(argv without git global options, the folder it acts on or None, git -c values)."""
    argv = list(argv)
    argv[0] = os.path.basename(argv[0])
    config = []
    if argv[0] == "git":
        rest, out = argv[1:], ["git"]
        while rest and rest[0].startswith("-"):
            opt = rest.pop(0)
            if opt in GIT_OPTS_WITH_VALUE and rest:
                opt, value = opt, rest.pop(0)
            elif opt[:2] in ("-C", "-c") and len(opt) > 2:
                opt, value = opt[:2], opt[2:]
            elif "=" in opt and opt.startswith("--"):
                opt, value = opt.split("=", 1)
            else:
                value = None
            if opt == "-C":
                cwd = chdir(cwd, value)
            elif opt == "-c":
                config.append(value or "")
            elif opt not in GIT_SAFE_OPTS:
                cwd = None  # --git-dir, --work-tree, --config-env, --bare, ...: folder unknown
        return out + rest, cwd, config
    return argv, cwd, config


KEEPS_CD = ("", ";", "&&", "\n")


def commands(cmd, cwd="", depth=0):
    """Every simple command in cmd as (normalised argv, folder or None, git -c values, assigned),
    including nested shells. The folder starts as cwd and changes with a `cd` that the shell keeps:
    not in a pipe, not after || or &. assigned: variables or env set on that command."""
    if depth > 5:
        return []
    out, seps = [], []
    parts, subs = split_top(cmd, seps)
    for sub in subs:
        out += commands(sub, None, depth + 1)
    for part, (before, after) in zip(parts, seps):
        try:
            argv = shlex.split(part, comments=True)
        except ValueError:
            argv = part.split()
        assigned = []
        argv = strip_wrappers(argv, assigned)
        if not argv:
            continue
        if argv[0] in ("cd", "pushd"):
            target = chdir(cwd, argv[1] if len(argv) > 1 else "~")
            kept = before in KEEPS_CD and after in KEEPS_CD and not assigned
            cwd = target if kept and target and os.path.isdir(target) else None
            continue
        if os.path.basename(argv[0]) in SHELLS:
            script = next((argv[i + 1] for i, a in enumerate(argv[:-1])
                           if a.startswith("-") and not a.startswith("--") and "c" in a), None)
            if script is not None:
                out += commands(script, cwd, depth + 1)
                continue
        out.append(normalise(argv, cwd) + (assigned,))
    return out


# --- rules -----------------------------------------------------------------------------------

def deny_patterns(*scopes):
    pats = []
    for line in DENY_FILE.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        s, pattern = line.split(None, 1)
        if s in scopes:
            prefix = pattern.endswith(":*")
            pats.append((shlex.split(pattern[:-2] if prefix else pattern), prefix, pattern))
    return pats


def matches(argv, words, prefix):
    return argv[:len(words)] == words if prefix else argv == words


def gh_api_write(argv, cwd):
    """(is_write, allowed_in_kickoff) for `gh api ...`."""
    method, fields, endpoint, query_texts, i = None, False, None, [], 2
    while i < len(argv):
        a = argv[i]
        if a in ("-X", "--method") and i + 1 < len(argv):
            method = argv[i + 1].upper(); i += 2; continue
        if a.startswith("--method="):
            method = a.split("=", 1)[1].upper(); i += 1; continue
        if a.startswith("-X") and len(a) > 2:
            method = a[2:].upper(); i += 1; continue
        value = None
        if a in ("-f", "-F", "--field", "--raw-field") and i + 1 < len(argv):
            value, step = argv[i + 1], 2
        elif a[:2] in ("-f", "-F") and len(a) > 2 and not a.startswith("--"):
            value, step = a[2:], 1
        elif a.startswith(("--field=", "--raw-field=")):
            value, step = a.split("=", 1)[1], 1
        if value is not None:
            fields = True
            if value.startswith("query="):
                query_texts.append(read_value(value[6:], cwd))
            i += step; continue
        if a == "--input":
            fields = True; i += 2; continue
        if a in ("-H", "--header", "--jq", "-q", "--template", "-t", "--hostname", "--cache") and i + 1 < len(argv):
            i += 2; continue
        if not a.startswith("-") and endpoint is None:
            endpoint = a
        i += 1
    endpoint = endpoint or ""
    if endpoint == "graphql":
        names = set()
        for q in query_texts:
            if q is None or re.search(r"\bmutation\b", q):
                body = q or ""
                inner = body[body.find("{") + 1:] if "{" in body else ""
                names |= set(re.findall(r"\b([A-Za-z_]\w*)\s*\(", inner)) or {"<unknown>"}
        if not names:
            return False, True
        return True, names <= ALLOWED_MUTATIONS
    write = (method not in (None, "GET")) or (fields and method != "GET")
    if not write:
        return False, True
    allowed = (method in (None, "POST")) and any(p.match(endpoint) for p in ALLOWED_REST_WRITES)
    return True, allowed


def read_value(v, cwd):
    if not v.startswith("@"):
        return v
    path = pathlib.Path(v[1:])
    if not path.is_absolute() and cwd:
        path = pathlib.Path(cwd) / path
    try:
        return path.read_text()
    except OSError:
        return None  # unreadable query file: treat as a write


def approved(task_dir, key):
    if not task_dir:
        return False
    status = pathlib.Path(task_dir) / "status.yaml"
    try:
        lines = status.read_text().splitlines()
    except OSError:
        return False
    in_approvals, current = False, None
    for line in lines:
        if re.match(r"^approvals:\s*$", line):
            in_approvals = True; continue
        if in_approvals and re.match(r"^\S", line):
            in_approvals = False
        if not in_approvals:
            continue
        m = re.match(r"^  (\w+):\s*$", line)
        if m:
            current = m.group(1); continue
        m = re.match(r"^    approved:\s*(\S+)", line)
        if m and current == key:
            return m.group(1).strip("'\"").lower() == "true"
    return False


def rewrites_history(argv, config=()):
    """git push that force-pushes or deletes a remote branch, also through git -c push settings."""
    if argv[:2] != ["git", "push"]:
        return False
    if any(c.lower().startswith(("remote.", "push.", "branch.")) for c in config):
        return True
    for a in argv[2:]:
        if a in ("--delete", "--mirror", "--prune") or a.startswith("--force"):
            return True
        if re.match(r"^-[a-zA-Z]*[fd]", a):
            return True
        if not a.startswith("-") and (a.startswith(("+", ":")) or ":+" in a):
            return True
    return False


def in_data_repo(path, root):
    """True when path (symlinks resolved) is in the data repo itself, not in a repo nested in it."""
    if not path or not root:
        return False
    path, root = pathlib.Path(os.path.realpath(path)), pathlib.Path(os.path.realpath(root))
    if path != root and root not in path.parents:
        return False
    for folder in [path, *path.parents]:
        if (folder / ".git").exists():
            return folder == root
        if folder == root:
            return False
    return False


def short(argv, limit=100):
    """The command as the owner sees it in the permission prompt: one line, at most limit chars."""
    text = " ".join(" ".join(argv).split())
    return text if len(text) <= limit else text[:limit - 1] + "…"


def check(cmd, env, cwd):
    """None to allow, or (decision, reason) with decision "deny" or "ask"."""
    scope = env.get("T2PR_SCOPE", "kickoff")
    task_dir = env.get("T2PR_TASK_DIR", "")
    data = env.get("T2PR_DATA_ROOT", "")
    data = data if data and data != env.get("T2PR_ENGINE_ROOT", "") else ""
    deny = deny_patterns("all", scope)
    ask = deny_patterns("ask") if scope == "kickoff" else []
    asks = []
    # The data-repo exception needs the folder named in the command itself (git -C, cd ... &&):
    # the hook's cwd is the session folder, not the shell's current folder.
    for argv, where, config, assigned in commands(cmd, ""):
        shown = " ".join(argv)
        for words, prefix, raw in deny:
            if matches(argv, words, prefix):
                return "deny", f"t2pr guard: '{shown}' is denied ({raw}, scope {scope}). " \
                               "If the user approved it, give them the exact command to run."
        if rewrites_history(argv, config):
            return "deny", f"t2pr guard: '{shown}' force-pushes or deletes a branch; t2pr never does that."
        if argv[:2] == ["gh", "api"]:
            write, allowed = gh_api_write(argv, cwd)
            if write and (scope == "prsum" or not allowed):
                return "deny", f"t2pr guard: '{shown}' writes through the GitHub API (scope {scope}). " \
                               "Only PR comments, thread replies and thread resolves, with the owner's permission."
            if write:
                asks.append(argv)
        if argv[:3] == ["git", "worktree", "add"] and not approved(task_dir, "implementation"):
            return "deny", "t2pr guard: implementation is not approved in status.yaml " \
                           "(approvals.implementation.approved). Ask the user to approve the plan first."
        if argv[:3] == ["git", "worktree", "remove"] and not approved(task_dir, "teardown"):
            return "deny", "t2pr guard: worktree teardown is not approved in status.yaml " \
                           "(approvals.teardown.approved). Ask the user before removing a worktree."
        if argv[:2] in (["git", "commit"], ["git", "push"]) and not config and not assigned \
                and in_data_repo(where, data):
            continue  # knowledge lines the owner approved in the capture form
        if any(matches(argv, words, prefix) for words, prefix, _ in ask):
            asks.append(argv)
    if asks:
        git_write = any(a[:2] in (["git", "commit"], ["git", "push"]) for a in asks)
        return "ask", "t2pr: needs your permission: " + "; ".join(short(a) for a in asks) + \
            (f". Data repo commits and pushes need no prompt: git -C {data} ..." if data and git_write else "")
    return None


def main():
    try:
        env = session()
    except Exception:  # never block a non-t2pr session because of a guard bug
        return 0
    if env.get("T2PR_SESSION") != "1":
        return 0
    try:
        data = json.loads(sys.stdin.read() or "{}")
        args = data.get("toolArgs", data.get("tool_input"))
        if isinstance(args, str):
            try:
                args = json.loads(args)
            except ValueError:
                args = {"command": args}
        cmd = args.get("command") if isinstance(args, dict) else None
        if not isinstance(cmd, str) or not cmd.strip():
            return 0
        result = check(cmd, env, data.get("cwd", ""))
    except Exception as e:  # inside a t2pr session, fail closed
        result = ("deny", f"t2pr guard error: {e}")
    if not result:
        return 0
    decision, reason = result
    print(json.dumps({"permissionDecision": decision, "permissionDecisionReason": reason}))
    print(reason, file=sys.stderr)
    return 2 if decision == "deny" else 0


if __name__ == "__main__":
    sys.exit(main())
