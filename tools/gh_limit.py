"""gh_limit: run gh with a call log and secondary-rate-limit backoff (#669).

GitHub's secondary (abuse) limit answers bursts with 403 "secondary rate
limit" (or 429) even when the quota is fine. Retrying at once makes it
worse. run() does this:
  - logs every call (epoch, caller, first two gh args, the tool's
    subcommand SUB, the parent program) to CALLS_LOG, so the top callers
    can be counted (tools/gh-limit-check --top, --by-parent; #819);
  - on a secondary-limit answer: records "blocked until T" in BLOCK_FILE
    (all tools see it), sleeps with jitter (honors "retry-after N" or
    "try again in N seconds" if gh prints it, else 60 s, doubling), retries
    at most RETRIES times, then returns the failure;
  - before a call, if the block is still on: sleeps it out when it is
    <= MAX_SLEEP, else fails at once (rc 75), so no tool adds to the storm.

Primary limit (#3560): an "API rate limit exceeded" answer is not a burst.
run() and the shim then ask `gh api rate_limit` which resource is spent (core
= REST `gh api PATH`, graphql = `gh api graphql` and every other gh command)
and write "blocked-RESOURCE" = its reset epoch. Calls to that resource fail
rc 75 at once (no sleep, no retry); the other resource runs. If rate_limit
fails, REST is blocked 60 s. If it shows nothing spent (#792: a second
counter), the old secondary path (sleep, retry) runs.

On a primary hit note_top() also saves the top callers of the last hour to
hit-top/UTC-HOUR (lines "caller count", most calls first), at most one file per
UTC hour, newest TOP_KEEP files kept (#3601). A secondary hit writes none.

Only stderr is matched (stdout may be card text). Log files over 1 MB are cut
to their newest half (GH_LIMIT_MAX_LOG_BYTES).

Per-caller pace (#4586, RCA gh-runaway-caller-blocks-fleet): pace(caller)
keeps a token bucket per caller in pace/CALLER (flock), GH_LIMIT_CALLER_PER_MIN
tokens a minute (150; 0 = off), holding at most one minute of tokens. A call
with no token sleeps until its token when that is <= MAX_SLEEP, else rc 75;
each paced call adds a "paced" row to hits.tsv. One runaway caller then waits
alone; the shared block is never written for it.

Env: GH_LIMIT_DIR (state dir), GH_LIMIT_RETRIES (2), GH_LIMIT_MAX_SLEEP (120),
GH_LIMIT_SLEEP_LOG (tests: append the seconds here instead of sleeping).
"""
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atomic_write import write_atomic  # noqa: E402  (#1102)

# A test that swaps gh (GH=fake) must not write the real state dir (call log,
# block file, board's cards cache): state is off then, unless GH_LIMIT_DIR is set.
ENABLED = "GH_LIMIT_DIR" in os.environ or "GH" not in os.environ
DIR = os.environ.get("GH_LIMIT_DIR",
                     os.path.expanduser("~/.local/state/claude-setup/gh-limit"))
CALLS_LOG = os.path.join(DIR, "calls.tsv")
BLOCK_FILE = os.path.join(DIR, "blocked-until")
HIT_LOG = os.path.join(DIR, "hits.tsv")
# #1339: also the primary "API rate limit already exceeded"
SECONDARY_RX = re.compile(r"secondary rate limit|abuse detection|rate limit (?:already )?exceeded", re.I)
RETRY_RX = re.compile(r"retry-after:?\s*(\d+)|(?:try again|retry)[^0-9]{0,30}?(\d+)\s*(?:second|sec)", re.I)
PRIMARY_RX = re.compile(r"API rate limit (?:already )?exceeded", re.I)
RESOURCES = ("core", "graphql")
TOP_DIR = os.path.join(DIR, "hit-top")
TOP_KEEP = 48  # #3601: hit-top files kept (two days of hours)
RATE_FAIL_BLOCK = 60  # #3560: seconds REST stays blocked when rate_limit fails
# gh api flags that take a value (their value is not the endpoint)
API_VALUE_FLAGS = {"-X", "--method", "-H", "--header", "-f", "--raw-field", "-F",
                   "--field", "-q", "--jq", "-t", "--template", "--input",
                   "--hostname", "--cache", "-p", "--preview"}
BASE_WAIT = 60
MAX_LOG_BYTES = int(os.environ.get("GH_LIMIT_MAX_LOG_BYTES", 1024 * 1024))
RC_BLOCKED = 75
SUB = ""  # #819: the calling tool's subcommand (tools/board sets it); "-" if none
# #819: programs that only start another one: the parent is above them
WRAPPERS = {"timeout", "env", "flock", "nice", "ionice", "setsid", "stdbuf", "nohup"}
INTERP_RX = re.compile(r"(python[0-9.]*|bash|sh|dash|zsh|node)$")
_parent = None


def is_secondary(text):
    return bool(SECONDARY_RX.search(text or ""))


def is_primary(text):
    """#3560: an "API rate limit exceeded" answer that is not a secondary one."""
    t = text or ""
    return bool(PRIMARY_RX.search(t)) and not re.search(r"secondary|abuse", t, re.I)


# #3609: gh subcommands that call REST (core), not GraphQL. Source: cli/cli
# trunk, each list/view goes through client.REST / RESTWithNext:
REST_CMDS = {
    "run",       # pkg/cmd/run/shared/shared.go (GetRuns, GetJob)
    "workflow",  # pkg/cmd/workflow/shared/shared.go (GetWorkflows)
    "cache",     # pkg/cmd/cache/shared/shared.go (GetCaches)
}


def resource_of(args):
    """#3560: the rate-limit resource a gh call (args after gh) draws on:
    "core" for `api PATH` (REST), "graphql" for `api graphql` and for every
    other command (gh issue/pr/project use GraphQL) except REST_CMDS, None for
    `api rate_limit` (free) or no args."""
    if not args:
        return None
    if args[0] in REST_CMDS:
        return "core"
    if args[0] != "api":
        return "graphql"
    skip = False
    for a in args[1:]:
        if skip:
            skip = False
        elif a in API_VALUE_FLAGS:
            skip = True
        elif not a.startswith("-"):
            path = a.strip("/")
            return None if path == "rate_limit" else ("graphql" if path == "graphql" else "core")
    return "core"


def _res_file(res):
    return os.path.join(DIR, f"blocked-{res}")


def primary_block(args):
    """#3560: (resource, reset epoch) if the call's resource is blocked by a
    primary limit that has not reset yet, else None."""
    res = resource_of(args)
    if not ENABLED or not res:
        return None
    try:
        until = float(open(_res_file(res)).read().strip())
    except (OSError, ValueError):
        return None
    return (res, until) if until > time.time() else None


def primary_message(res, until):
    when = time.strftime("%H:%M:%SZ", time.gmtime(until))
    return (f"gh blocked by a GitHub primary rate limit on {res} until {when} "
            f"(epoch {int(until)}), {int(until - time.time())} more seconds")


def note_top():
    """#3601: on a primary hit save the callers of the last hour from calls.tsv,
    most calls first, as hit-top/YYYY-MM-DDTHH (UTC). One file per hour: if it
    exists, do nothing. Keeps the newest TOP_KEEP files. Never raises.
    GH_LIMIT_NOW (tests) replaces the clock."""
    if not ENABLED:
        return
    now = float(os.environ.get("GH_LIMIT_NOW") or time.time())
    path = os.path.join(TOP_DIR, time.strftime("%Y-%m-%dT%H", time.gmtime(now)))
    try:
        if os.path.exists(path):
            return
        counts = {}
        with open(CALLS_LOG) as f:
            for line in f:
                c = line.rstrip("\n").split("\t")
                if len(c) >= 2 and c[0].isdigit() and int(c[0]) > now - 3600:
                    counts[c[1]] = counts.get(c[1], 0) + 1
        rows = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))
        os.makedirs(TOP_DIR, exist_ok=True)
        write_atomic(path, "".join(f"{k} {v}\n" for k, v in rows))
        for old in sorted(os.listdir(TOP_DIR))[:-TOP_KEEP]:
            os.remove(os.path.join(TOP_DIR, old))
    except OSError:
        pass


def note_primary(gh, args):
    """#3560: after a primary-limit answer: read `gh api rate_limit` and block
    each resource with remaining 0 until its reset. rate_limit failing blocks
    REST for RATE_FAIL_BLOCK s. Nothing spent: GraphQL blocks for
    GH_LIMIT_UNSEEN_S (900). Returns True if a block was written."""
    if not ENABLED:
        return False
    note_top()
    import json
    import subprocess  # lazy (#1625)
    blocks = {}
    res = None
    try:
        r = subprocess.run([gh, "api", "rate_limit"], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, text=True, timeout=30,
                           env=dict(os.environ, GH_SHIM_SKIP="1"))
        if r.returncode == 0:
            res = json.loads(r.stdout)["resources"]
            for name in RESOURCES:
                if int(res[name]["remaining"]) <= 0:
                    blocks[name] = float(res[name]["reset"])
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        res = None
    if res is None:
        blocks = {"core": time.time() + RATE_FAIL_BLOCK}
    elif not blocks:
        # #4577: answer was primary, nothing shows as spent: only GraphQL
        # waits (REST keeps running) for GH_LIMIT_UNSEEN_S seconds
        blocks = {"graphql": time.time() + float(os.environ.get("GH_LIMIT_UNSEEN_S", "900"))}
    try:
        os.makedirs(DIR, exist_ok=True)
        for name, until in blocks.items():
            write_atomic(_res_file(name), str(until))
    except OSError:
        pass
    return bool(blocks)


def retry_after(text):
    m = RETRY_RX.search(text or "")
    return int(m.group(1) or m.group(2)) if m else None


def _trim(path):
    """If path is over MAX_LOG_BYTES, keep its newest half (whole lines):
    write a temp file, then os.replace, so a reader never sees half a file."""
    if os.path.getsize(path) <= MAX_LOG_BYTES:
        return
    with open(path, "rb") as f:
        f.seek(-(MAX_LOG_BYTES // 2), os.SEEK_END)
        data = f.read()
    data = data.split(b"\n", 1)[-1]  # drop the cut first line
    write_atomic(path, data)


def _append(path, line):
    if not ENABLED:
        return
    try:
        os.makedirs(DIR, exist_ok=True)
        if os.path.exists(path):
            _trim(path)
        with open(path, "a") as f:
            f.write(line + "\n")
    except OSError:
        pass  # logging must never break a tool


def _sleep(sec):
    log = os.environ.get("GH_LIMIT_SLEEP_LOG")
    if log:
        _append(log, f"{sec:.1f}")
        try:
            os.remove(BLOCK_FILE)  # the pretend wait is over
        except OSError:
            pass
    else:
        time.sleep(sec)


PACE_DIR = os.path.join(DIR, "pace")
# #4586: the busiest normal minute in calls.tsv (12k rows, to 2026-12-31) was
# 112 (collect-planner-feeds); a runaway minute had 774.
PACE_DEFAULT = 150


def pace(caller, args=()):
    """#4586: take one token from caller's bucket. Returns (wait, msg):
    (0, "") go now; (S, "") sleep S s first (already slept unless
    GH_LIMIT_SLEEP_LOG); (S, msg) S > MAX_SLEEP: refuse with rc 75 and msg.
    Off (0, "") when state is off or GH_LIMIT_CALLER_PER_MIN is 0. Never
    raises. GH_LIMIT_NOW (tests) replaces the clock."""
    try:
        rate = float(os.environ.get("GH_LIMIT_CALLER_PER_MIN", PACE_DEFAULT))
    except ValueError:
        rate = PACE_DEFAULT
    if not ENABLED or rate <= 0:
        return 0.0, ""
    import fcntl
    cap = float(os.environ.get("GH_LIMIT_MAX_SLEEP", "120"))
    name = re.sub(r"[^A-Za-z0-9._-]", "_", caller or "?")[:60] or "_"
    wait = 0.0
    try:
        os.makedirs(PACE_DIR, exist_ok=True)
        with open(os.path.join(PACE_DIR, name), "a+") as f:  # plain-write: flocked state
            fcntl.flock(f, fcntl.LOCK_EX)
            now = float(os.environ.get("GH_LIMIT_NOW") or time.time())
            f.seek(0)
            try:
                tokens, ts = (float(x) for x in f.read().split()[:2])
            except ValueError:
                tokens, ts = rate, now
            tokens = min(rate, tokens + max(0.0, now - ts) * rate / 60)
            if tokens < 1:
                wait = (1 - tokens) * 60 / rate
            if wait <= cap:
                tokens -= 1  # a sleeper reserves its token (may go below 0)
            f.seek(0)
            f.truncate()
            f.write(f"{tokens:.4f} {now:.3f}\n")
    except OSError:
        return 0.0, ""
    if wait <= 0:
        return 0.0, ""
    _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(list(args)[:2])}\tpaced")
    if wait > cap:
        return wait, (f"gh paced: {caller} is over {rate:g} gh calls a minute; "
                      f"next call in {int(wait)} s (GH_LIMIT_CALLER_PER_MIN)")
    _sleep(wait)
    return wait, ""


def blocked_for():
    if not ENABLED:
        return 0.0
    try:
        return max(0.0, float(open(BLOCK_FILE).read().strip()) - time.time())
    except (OSError, ValueError):
        return 0.0


def wait_for(attempt, hint):
    """Seconds to wait after the attempt-th secondary hit: the server's
    hint if given, else BASE_WAIT * 2^attempt; plus 0-50% jitter."""
    import random  # lazy (#1625): 25 ms of import on every shim call
    base = hint if hint else BASE_WAIT * (2 ** attempt)
    return base * (1 + random.random() * 0.5)


def _proc(pid):
    """(ppid, argv) of a process from /proc, or (0, []) if unreadable."""
    try:
        with open(f"/proc/{pid}/stat") as f:
            ppid = int(f.read().rsplit(")", 1)[1].split()[1])
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            args = [x.decode(errors="replace") for x in f.read().split(b"\0") if x]
        return ppid, args
    except (OSError, ValueError, IndexError):
        return 0, []


def program_name(args):
    """#819: the program an argv runs: the script for an interpreter
    (python3 -I tools/board -> board), else argv[0]'s base name. None for
    a wrapper (timeout, env, ...) or inline code (bash -c, python -c)."""
    if not args:
        return None
    name = os.path.basename(args[0])
    if name in WRAPPERS:
        return None
    if INTERP_RX.fullmatch(name):
        for a in args[1:]:
            if a == "-c":
                return None
            if not a.startswith("-"):
                return os.path.basename(a)
        return None
    return name


def parent_name(pid=None, depth=6):
    """#819: name of the nearest ancestor that is a real program (skips
    wrappers and `bash -c`), e.g. route-cards-to-workers, doing, claude.
    "?" when /proc cannot tell (not Linux, parent gone).
    #5211: GH_LIMIT_PARENT names a detached child (its real parent has
    exited, so /proc says systemd): board's background refresh sets it."""
    if os.environ.get("GH_LIMIT_PARENT"):
        return os.environ["GH_LIMIT_PARENT"]
    pid = os.getppid() if pid is None else pid
    for _ in range(depth):
        if pid <= 1:
            return "init"
        pid, args = _proc(pid)
        name = program_name(args)
        if name:
            return name
        if not args:
            break
    return "?"


def log_call(caller, args, sub="-", parent="?"):
    """One calls.tsv row (#819 format, used by run() and tools/gh-shim/gh,
    #820): epoch, caller, first two gh args, the tool's subcommand ("-" if
    none), the caller's parent program ("?" if unknown)."""
    _append(CALLS_LOG, f"{int(time.time())}\t{caller}\t{' '.join(args[:2])}"
                       f"\t{sub or '-'}\t{parent or '?'}")


# #3394: calls.tsv "first two args" that make a content-generating request
WRITE_CALLS = {"issue close", "issue create", "issue comment", "issue edit",
               "issue reopen", "pr create", "pr merge", "pr comment", "pr edit",
               "pr close", "pr review", "label create", "label edit",
               "project item-edit", "project item-add", "project item-create",
               "api --method", "api -X"}


def content_writes(window=3600, path=None, now=None):
    """#3394: how many content-generating gh calls calls.tsv logged in the last
    window seconds (GitHub allows 500/h, secondary limit). An api call with
    --method counts even if it was a GET: it errs on the safe side. 0 if the
    log is off or missing."""
    path = path or (CALLS_LOG if ENABLED else None)
    if not path:
        return 0
    cut = (time.time() if now is None else now) - window
    n = 0
    try:
        with open(path) as f:
            for line in f:
                c = line.rstrip("\n").split("\t")
                if len(c) >= 3 and c[0].isdigit() and int(c[0]) > cut and c[2] in WRITE_CALLS:
                    n += 1
    except OSError:
        return 0
    return n


def note_hit(err, caller, args, attempt=0, gh=None):
    """On a secondary-limit answer in err (stderr text): log the hit and write
    the shared block-until mark. Returns True if err was a limit answer.
    Docs: 403/429, retry-after, else wait at least a minute, then exponential.
    #3560: with gh given, a primary answer blocks only the spent resource
    (note_primary) and writes no shared mark, unless nothing shows as spent."""
    if not is_secondary(err):
        return False
    if gh and is_primary(err) and note_primary(gh, args):
        _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(args[:2])}\tprimary")
        return True
    cap = float(os.environ.get("GH_LIMIT_MAX_SLEEP", "120"))
    w = min(wait_for(attempt, retry_after(err)), cap)
    _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(args[:2])}\tsecondary")
    try:
        if ENABLED:
            os.makedirs(DIR, exist_ok=True)
            write_atomic(BLOCK_FILE, str(time.time() + w))
    except OSError:
        pass
    return True


# RCA 0040 (#4080): a test that sets HOME, STATE_DIR or XDG_STATE_HOME to a
# temp dir but still reaches the real gh must not write to GitHub. No env var
# turns this off; a test fakes gh instead. A gh under a temp dir IS a fake
# (tests write theirs to mktemp -d), so it runs.
RC_GUARD = 78
GUARD_VARS = ("HOME", "STATE_DIR", "XDG_STATE_HOME")
WRITE_VERBS = {
    "issue": {"create", "edit", "close", "comment", "reopen", "delete", "lock",
              "unlock", "transfer", "pin", "unpin", "develop"},
    "pr": {"create", "merge", "comment", "review", "edit", "close", "reopen",
           "ready", "lock", "unlock", "update-branch"},
    "label": {"create", "edit", "delete", "clone"},
    "project": {"create", "edit", "delete", "close", "copy", "link", "unlink",
                "mark-template", "field-create", "field-delete", "item-add",
                "item-archive", "item-create", "item-delete", "item-edit"},
    "repo": {"create", "delete", "edit", "fork", "archive", "unarchive", "rename"},
    "release": {"create", "delete", "edit", "upload", "delete-asset"},
    "secret": {"set", "delete"}, "variable": {"set", "delete"},
    "workflow": {"run", "enable", "disable"},
    "run": {"rerun", "cancel", "delete"},
    "gist": {"create", "edit", "delete"}, "cache": {"delete"},
}
FIELD_FLAGS = ("-f", "--raw-field", "-F", "--field")


def _api_write(args):
    """gh api ARGS: a write if the method is not GET, or (no method given) a
    field or --input makes gh send POST; graphql only for a mutation."""
    method, fields, graphql, i = None, [], False, 0
    while i < len(args):
        a = args[i]
        nxt = args[i + 1] if i + 1 < len(args) else ""
        if a in ("-X", "--method"):
            method, i = nxt, i + 2
            continue
        if a.startswith("--method="):
            method = a.split("=", 1)[1]
        elif a.startswith("-X") and len(a) > 2:
            method = a[2:]
        elif a in FIELD_FLAGS or a == "--input":
            fields.append(nxt)
            i += 2
            continue
        elif a.startswith(("--raw-field=", "--field=")):
            fields.append(a.split("=", 1)[1])
        elif a in API_VALUE_FLAGS:
            i += 2
            continue
        elif not a.startswith("-") and a.strip("/") == "graphql":
            graphql = True
        i += 1
    if graphql:
        for f in fields:
            v = f.split("=", 1)[-1]
            if v.startswith("@"):
                try:
                    v = open(v[1:], encoding="utf-8", errors="replace").read()
                except OSError:
                    return True  # unreadable query: the safe side
            if re.search(r"\bmutation\b", v):
                return True
        return False
    if method:
        return method.upper() != "GET"
    return bool(fields)


def write_verb(args):
    """The write verb of gh ARGS ("issue create", "api -X POST"), or ""."""
    if not args:
        return ""
    if args[0] == "api":
        return "api " + " ".join(args[1:3]) if _api_write(args[1:]) else ""
    if len(args) > 1 and args[1] in WRITE_VERBS.get(args[0], ()):
        return f"{args[0]} {args[1]}"
    return ""


def _temp_roots():
    import pwd
    try:
        home = os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir)
    except KeyError:
        home = ""
    roots = {"/tmp", "/var/tmp"}
    t = os.environ.get("TMPDIR")
    if t:
        t = os.path.realpath(t)
        # a TMPDIR of / or the real home would refuse every write
        if t != "/" and not (home + "/").startswith(t.rstrip("/") + "/"):
            roots.add(t)
    return [os.path.realpath(r) for r in roots]


def _under(path, roots):
    p = os.path.realpath(path)
    return any(p == r or p.startswith(r.rstrip("/") + "/") for r in roots)


def guard_refusal(args, gh, caller):
    """RCA 0040: the refusal line if gh ARGS is a write to the real gh while
    HOME, STATE_DIR or XDG_STATE_HOME is under a temp dir, else "". Also
    writes one row to guard.tsv. gh: path or name of the gh to run."""
    verb = write_verb(list(args))
    if not verb:
        return ""
    roots = _temp_roots()
    hit = [(v, os.environ[v]) for v in GUARD_VARS
           if os.environ.get(v) and _under(os.environ[v], roots)]
    if not hit:
        return ""
    import shutil
    path = gh if os.sep in (gh or "") else shutil.which(gh or "gh")
    # a fake gh lives in the test's temp dir; GH_GUARD_FAKE_IS_REAL=1 (tests
    # of this guard) only makes it stricter
    if path and _under(path, roots) and not os.environ.get("GH_GUARD_FAKE_IS_REAL"):
        return ""
    var, val = hit[0]
    msg = (f"gh guard: refused '{verb}' from {caller}: {var}={val} is a temp dir "
           f"(a test?); fake gh instead (RCA 0040)")
    try:
        import pwd
        d = DIR if "GH_LIMIT_DIR" in os.environ else os.path.join(
            pwd.getpwuid(os.getuid()).pw_dir, ".local/state/claude-setup/gh-limit")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "guard.tsv"), "a") as f:  # plain-write: one row
            f.write(f"{int(time.time())}\t{caller}\t{verb}\t{var}={val}\n")
    except Exception:
        pass
    return msg


def run(argv, timeout=60, caller=None, out_path=None):
    """argv = [gh, ...]. Returns subprocess.CompletedProcess (text).
    out_path (#1624): stdout goes to that file (r.stdout is ""), so a big
    answer is never held in memory here; the caller reads it by line."""
    global _parent
    import subprocess  # lazy (#1625)
    caller = caller or os.path.basename(sys.argv[0] or "?")
    cap = float(os.environ.get("GH_LIMIT_MAX_SLEEP", "120"))
    retries = int(os.environ.get("GH_LIMIT_RETRIES", "2"))
    g = guard_refusal(argv[1:], argv[0], caller)
    if g:
        print(g, file=sys.stderr)
        return subprocess.CompletedProcess(argv, RC_GUARD, "", g)
    for attempt in range(retries + 1):
        pb = primary_block(argv[1:])
        if pb:
            return subprocess.CompletedProcess(argv, RC_BLOCKED, "", primary_message(*pb))
        b = blocked_for()
        if b > cap:
            return subprocess.CompletedProcess(
                argv, RC_BLOCKED, "",
                f"gh blocked by a GitHub secondary rate limit for {int(b)} more seconds")
        if b > 0:
            _sleep(b)
        if attempt == 0:  # #4586: retries are already slowed by the block
            pw, pmsg = pace(caller, argv[1:3])
            if pmsg:
                return subprocess.CompletedProcess(argv, RC_BLOCKED, "", pmsg)
        if ENABLED and _parent is None:  # #819: once per process
            _parent = parent_name()
        log_call(caller, argv[1:3], SUB, _parent)
        # GH_SHIM_SKIP: this row is logged; tools/gh-shim/gh must not add another (#820)
        kw = dict(stderr=subprocess.PIPE, text=True, timeout=timeout,
                  env=dict(os.environ, GH_SHIM_SKIP="1"))
        if out_path:
            with open(out_path, "w") as fo:  # plain-write: one-shot output, #1624
                r = subprocess.run(argv, stdout=fo, **kw)
            r.stdout = ""
        else:
            r = subprocess.run(argv, stdout=subprocess.PIPE, **kw)
        out = r.stderr or ""  # stderr only: a card body in stdout may quote the limit
        if r.returncode == 0 or not is_secondary(out):
            return r
        if is_primary(out) and note_primary(argv[0], argv[1:]):
            _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(argv[1:3])}\tprimary")
            return r  # #3560: only that resource is blocked; no sleep, no retry
        note_hit(out, caller, argv[1:], attempt)
        # the loop top sleeps out the block we just wrote
    return r
