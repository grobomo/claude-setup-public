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

Only stderr is matched (stdout may be card text). Log files over 1 MB are cut
to their newest half (GH_LIMIT_MAX_LOG_BYTES).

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
    "?" when /proc cannot tell (not Linux, parent gone)."""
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


def note_hit(err, caller, args, attempt=0):
    """On a secondary-limit answer in err (stderr text): log the hit and write
    the shared block-until mark. Returns True if err was a limit answer.
    Docs: 403/429, retry-after, else wait at least a minute, then exponential."""
    if not is_secondary(err):
        return False
    cap = float(os.environ.get("GH_LIMIT_MAX_SLEEP", "120"))
    w = min(wait_for(attempt, retry_after(err)), cap)
    _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(args[:2])}")
    try:
        if ENABLED:
            os.makedirs(DIR, exist_ok=True)
            write_atomic(BLOCK_FILE, str(time.time() + w))
    except OSError:
        pass
    return True


def run(argv, timeout=60, caller=None, out_path=None):
    """argv = [gh, ...]. Returns subprocess.CompletedProcess (text).
    out_path (#1624): stdout goes to that file (r.stdout is ""), so a big
    answer is never held in memory here; the caller reads it by line."""
    global _parent
    import subprocess  # lazy (#1625)
    caller = caller or os.path.basename(sys.argv[0] or "?")
    cap = float(os.environ.get("GH_LIMIT_MAX_SLEEP", "120"))
    retries = int(os.environ.get("GH_LIMIT_RETRIES", "2"))
    for attempt in range(retries + 1):
        b = blocked_for()
        if b > cap:
            return subprocess.CompletedProcess(
                argv, RC_BLOCKED, "",
                f"gh blocked by a GitHub secondary rate limit for {int(b)} more seconds")
        if b > 0:
            _sleep(b)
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
        note_hit(out, caller, argv[1:], attempt)
        # the loop top sleeps out the block we just wrote
    return r
