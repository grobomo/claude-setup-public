#!/usr/bin/env python3
"""Check the credential inventory (research #99, plan token-inventory).

Reads a private Markdown table (never secret values), then checks:
- each listed file exists, is owned by you, mode 600 or 400
- expiry: a date, or a live check (claude-auth, gh-auth)
- no unlisted credential-like files under the scan roots

Inventory rows (pipe table, header row skipped):
| name | kind | path | check | expires | can do | used by | rotate |
kind: cred (a credential file) or ignore (a glob the scan skips).
check: none, claude-auth, gh-auth (fixed list: no commands from
the file). expires: YYYY-MM-DD, never, unknown, or auto (from check).

Usage:
  check-token-inventory.py [--post OWNER/REPO#N] [--all]
  --post: comment on that issue, only when the problem list changed
          since the last post (state file), so one problem = one post.
  --all:  print the full report, not just problems.
Worker logins (#3380): for each worker user (claude2..claude9 that
exist, not you; WORKER_USERS overrides, space list) it runs
`tools/as-worker USER token-inventory CLAUDE auth status` and checks
loggedIn and loginExpiresAt like the claude-auth row. A worker that
cannot be read (sudo refused, no JSON) is one 'skipped (WHY)' info
line, never a problem.
Setup-token logins (#3503): a worker whose login lives only in
~/.config/claude-setup/claude-oauth-token (login-claude-with-setup-token.sh)
looks LOGGED OUT unless that token is loaded. So the worker command loads
it as CLAUDE_CODE_OAUTH_TOKEN (the value never leaves the worker's shell)
and prints the file's mtime; the expiry is that date + 365 days.
--all then prints "renewal batches" from RENEW_GROUPS (default
"A=claude,claude2 B=claude3,claude4 C=claude5,claude6"): due date = 5 days
before the first expiry in the group; a user not read on this host is unknown.
Env: TOKEN_INVENTORY, RENEW_GROUPS, CLAUDE_BIN, GH, WARN_DAYS (default 10),
     WORKER_USERS, AS_WORKER (path of tools/as-worker),
     STATE_DIR, SCAN_ROOTS (colon list, relative to $HOME), NOW (test).
Master log (#2922, part of #1728): one line per finding class to
tools/master-log (part tokens): token.expiring at level 2 (expired or
inside the warn window), token.unknown at level 1 (everything else).
The message holds only a count and the inventory names of expiring
rows, never a value. Best effort: a failing master-log changes nothing.
Env MASTER_LOG_CMD replaces the command (tests).
Exit: 0 no problems, 1 problems, 2 bad usage or no inventory.
"""
import datetime as dt
import fnmatch
import hashlib
import json
import os
import pwd
import re
import shutil
import stat
import subprocess
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402  (#1102)
TAG = "[L4 token-inventory]"  # #434: own speaker tag (board tag L4 token-inventory)

HOME = os.path.expanduser("~")
INV = os.environ.get("TOKEN_INVENTORY",
                     os.path.join(HOME, "claude-setup-private/wiki/token-inventory.md"))
CLAUDE = os.environ.get("CLAUDE_BIN") or shutil.which("claude") or "claude"
GH = os.environ.get("GH", "gh")
WARN = int(os.environ.get("WARN_DAYS", "10"))
STATE = os.path.join(os.environ.get("STATE_DIR", os.path.join(HOME, ".local/state/claude-setup")),
                     "token-inventory-last")
ROOTS = os.environ.get("SCAN_ROOTS", ".config:.claude:.ssh:.local/state").split(":")
# Names that usually hold a credential. Public keys are not secrets.
PATTERNS = ["*token*", "*credential*", "*secret", "*secret.*", "*secrets*",
            "hosts.yml", "id_*", "*.key", "*.pem", "*.p12", "*.env", ".netrc"]
# Code, docs and unit files are not credential stores.
SKIP_EXT = (".pub", ".py", ".md", ".js", ".ts", ".sh", ".html", ".service",
            ".timer", ".txt", ".pyc")
CHECKS = ("none", "claude-auth", "gh-auth")
AS_WORKER = os.environ.get("AS_WORKER") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools", "as-worker")


def today():
    n = os.environ.get("NOW")
    return dt.date.fromisoformat(n) if n else dt.date.today()


def expand(p):
    return os.path.join(HOME, p[2:]) if p.startswith("~/") else p


def read_inventory(path):
    rows = []
    for line in open(path, encoding="utf-8"):
        cells = [c.strip().strip("`") for c in line.strip().strip("|").split("|")]
        if not line.lstrip().startswith("|") or len(cells) < 5:
            continue
        if cells[0].lower() == "name" or set(cells[0]) <= set("-: "):
            continue
        rows.append(dict(zip(("name", "kind", "path", "check", "expires"), cells[:5])))
    return rows


def run(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout
    except (OSError, subprocess.TimeoutExpired):
        return 127, ""


def live_check(kind):
    """-> (ok, expiry date or None, note). Never prints secrets."""
    if kind == "claude-auth":
        rc, out = run([CLAUDE, "auth", "status"])
        try:
            d = json.loads(out)
        except ValueError:
            return False, None, f"claude auth status failed (exit {rc})"
        if not d.get("loggedIn"):
            return False, None, "Claude is LOGGED OUT: run `claude auth login`"
        exp = d.get("loginExpiresAt")
        return True, dt.date.fromisoformat(exp[:10]) if exp else None, ""
    if kind == "gh-auth":
        rc, _ = run([GH, "auth", "status"])
        return rc == 0, None, "" if rc == 0 else "gh is LOGGED OUT: run `gh auth login`"
    return True, None, ""


def me_name():
    try:
        return pwd.getpwuid(os.getuid()).pw_name
    except KeyError:
        return ""


def workers():
    if "WORKER_USERS" in os.environ:
        names = os.environ["WORKER_USERS"].split()
    else:
        names = sorted(u.pw_name for u in pwd.getpwall()
                       if re.fullmatch(r"claude[2-9]", u.pw_name))
    try:
        me = pwd.getpwuid(os.getuid()).pw_name
    except KeyError:
        me = None
    return [n for n in names if n != me and re.fullmatch(r"claude[2-9]", n)]


TOKEN_FILE = ".config/claude-setup/claude-oauth-token"
TOKEN_DAYS = 365
RENEW_LEAD = 5
# Runs as the worker (through as-worker): load the setup-token if there is
# one, print its mtime on a first line, then the auth status.
WORKER_SH = ('f="$HOME/' + TOKEN_FILE + '"; if [ -r "$f" ]; then '
             'echo "TOKEN_MTIME $(stat -c %Y "$f")"; '
             'export CLAUDE_CODE_OAUTH_TOKEN="$(cat "$f")"; fi; '
             'exec "$0" auth status')


def worker_logins(problems, info, exps):
    """#3380: each worker's own claude login, read through as-worker."""
    for w in workers():
        name = f"{w} login"
        rc, out = run([AS_WORKER, w, "token-inventory", "sh", "-c", WORKER_SH, CLAUDE])
        tok = None
        m = re.match(r"TOKEN_MTIME (\d+)\n", out)
        if m:
            out = out[m.end():]
            tok = dt.date.fromtimestamp(int(m.group(1))) + dt.timedelta(days=TOKEN_DAYS)
        try:
            d = json.loads(out)
            if not isinstance(d, dict):
                raise ValueError
        except ValueError:
            info.append(f"{name}: skipped (cannot read auth status, exit {rc})")
            continue
        if not d.get("loggedIn"):
            problems.append(f"{name}: {w} is LOGGED OUT: log in as {w}")
            continue
        exp = d.get("loginExpiresAt")
        try:
            exp = dt.date.fromisoformat(exp[:10]) if exp else None
        except ValueError:
            exp = None
        exp = tok or exp
        if not exp:
            info.append(f"{name}: expires unknown")
            continue
        exps[w] = exp
        left = (exp - today()).days
        if left < 0:
            problems.append(f"{name}: EXPIRED {exp}")
        elif left <= WARN:
            problems.append(f"{name}: expires {exp} ({left} days): renew")
        info.append(f"{name}: expires {exp} ({left} days)")


def renewal_batches(exps, known):
    """Lines for --all: per group the due date, or unknown."""
    groups = os.environ.get("RENEW_GROUPS", "A=claude,claude2 B=claude3,claude4 C=claude5,claude6")
    out = ["renewal batches:"]
    for g in groups.split():
        label, _, members = g.partition("=")
        users = [u for u in members.split(",") if u]
        parts = [f"{u} {exps[u]}" if u in exps else f"{u} unknown"
                 + ("" if u in known else " (not on this host)") for u in users]
        got = [exps[u] for u in users if u in exps]
        due = f"renew by {min(got) - dt.timedelta(days=RENEW_LEAD)}" if got else "due unknown"
        out.append(f"  {label}: {due} ({', '.join(parts)})")
    return out


def check(rows):
    problems, info, listed, ignores = [], [], set(), []
    exps = {}
    for r in rows:
        if r["kind"] == "ignore":
            ignores.append(expand(r["path"]))
            continue
        if r["kind"] != "cred":
            problems.append(f"{r['name']}: unknown kind '{r['kind']}'")
            continue
        p = expand(r["path"])
        listed.add(p)
        if r["path"] not in ("", "-"):
            try:
                st = os.lstat(p)
                mode = stat.S_IMODE(st.st_mode)
                if st.st_uid != os.getuid():
                    problems.append(f"{r['name']}: {r['path']} not owned by you")
                if mode not in (0o600, 0o400):
                    problems.append(f"{r['name']}: {r['path']} mode {mode:o}, want 600")
            except FileNotFoundError:
                problems.append(f"{r['name']}: {r['path']} is missing")
        if r["check"] not in CHECKS:
            problems.append(f"{r['name']}: unknown check '{r['check']}'")
            continue
        ok, exp, note = live_check(r["check"])
        if not ok:
            problems.append(f"{r['name']}: {note}")
        e = r["expires"]
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", e):
            exp = dt.date.fromisoformat(e)
        if exp and r["check"] == "claude-auth":
            exps[me_name()] = exp
        if exp:
            left = (exp - today()).days
            if left < 0:
                problems.append(f"{r['name']}: EXPIRED {exp}")
            elif left <= WARN:
                problems.append(f"{r['name']}: expires {exp} ({left} days): renew")
            info.append(f"{r['name']}: expires {exp} ({left} days)")
        else:
            info.append(f"{r['name']}: expires {e or 'unknown'}")
    worker_logins(problems, info, exps)
    info.extend(renewal_batches(exps, set(workers()) | {me_name()}))
    for root in ROOTS:
        for d, dirs, files in os.walk(os.path.join(HOME, root)):
            dirs[:] = [x for x in dirs if x not in (".git", "node_modules", "__pycache__")]
            for f in files:
                p = os.path.join(d, f)
                if p in listed or f.endswith(SKIP_EXT):
                    continue
                if any(fnmatch.fnmatch(f, pat) for pat in PATTERNS) and \
                        not any(fnmatch.fnmatch(p, g) for g in ignores):
                    problems.append(f"unlisted: ~/{os.path.relpath(p, HOME)}")
    return problems, info


def master_log(problems):
    """#2922: one line per finding class, best effort (like
    check-disk-usage.py, #2908): any failure is swallowed."""
    exp = [p for p in problems if re.search(r": (EXPIRED |expires \d)", p)]
    other = [p for p in problems if p not in exp]
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    names = ", ".join(sorted({p.split(":")[0] for p in exp}))
    for kind, level, found, msg in (
            ("token.expiring", 2, exp, f"{len(exp)} token(s) expired or expiring: {names}"),
            ("token.unknown", 1, other, f"{len(other)} token inventory problem(s), see the alert")):
        if not found:
            continue
        try:
            subprocess.run([cmd, "add", "tokens", kind, str(level), "inventory",
                            msg[:200]], stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                           timeout=20)
        except Exception:  # noqa: BLE001 -- logging is best effort
            pass


def post(target, problems):
    m = re.fullmatch(r"([\w.-]+/[\w.-]+)#(\d+)", target)
    if not m:
        print("check-token-inventory: --post wants OWNER/REPO#N", file=sys.stderr)
        return 2
    key = hashlib.sha256("\n".join(sorted(problems)).encode()).hexdigest()
    old = open(STATE).read().strip() if os.path.exists(STATE) else None
    if key == old:
        return 0
    if problems:
        body = TAG + " Token check: problems\n\n" + "\n".join(f"- {p}" for p in problems)
    elif old is None:
        body = TAG + " Token check: started, no problems"
    else:
        body = TAG + " Token check: all clear again"
    rc, _ = run([GH, "api", f"repos/{m.group(1)}/issues/{m.group(2)}/comments",
                 "-f", "body=" + body])
    if rc != 0:
        print("check-token-inventory: post failed", file=sys.stderr)
        return 1
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    write_atomic(STATE, key + "\n")
    return 0


def main(argv):
    target, full = None, False
    i = 0
    while i < len(argv):
        if argv[i] == "--post" and i + 1 < len(argv):
            target, i = argv[i + 1], i + 2
        elif argv[i] == "--all":
            full, i = True, i + 1
        else:
            print(__doc__.split("Env:")[0], file=sys.stderr)
            return 2
    if not os.path.exists(INV):
        print(f"check-token-inventory: no inventory at {INV}", file=sys.stderr)
        return 2
    problems, info = check(read_inventory(INV))
    for p in problems:
        print("PROBLEM:", p)
    if full:
        for line in info:
            print(line)
    if not problems:
        print("token check: no problems")
    master_log(problems)
    prc = post(target, problems) if target else 0
    if prc:
        return prc
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
