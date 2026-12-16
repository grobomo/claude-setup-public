"""gh_limit: run gh with a call log and secondary-rate-limit backoff (#669).

GitHub's secondary (abuse) limit answers bursts with 403 "secondary rate
limit" (or 429) even when the quota is fine. Retrying at once makes it
worse. run() does this:
  - logs every call (epoch, caller, first two gh args) to CALLS_LOG, so the
    top callers can be counted (tools/gh-limit-check --top);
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
import random
import re
import subprocess
import sys
import time

# A test that swaps gh (GH=fake) must not write the real state dir (call log,
# block file, board's cards cache): state is off then, unless GH_LIMIT_DIR is set.
ENABLED = "GH_LIMIT_DIR" in os.environ or "GH" not in os.environ
DIR = os.environ.get("GH_LIMIT_DIR",
                     os.path.expanduser("~/.local/state/claude-setup/gh-limit"))
CALLS_LOG = os.path.join(DIR, "calls.tsv")
BLOCK_FILE = os.path.join(DIR, "blocked-until")
HIT_LOG = os.path.join(DIR, "hits.tsv")
SECONDARY_RX = re.compile(r"secondary rate limit|abuse detection|rate limit exceeded.*retry", re.I)
RETRY_RX = re.compile(r"retry-after:?\s*(\d+)|(?:try again|retry)[^0-9]{0,30}?(\d+)\s*(?:second|sec)", re.I)
BASE_WAIT = 60
MAX_LOG_BYTES = int(os.environ.get("GH_LIMIT_MAX_LOG_BYTES", 1024 * 1024))
RC_BLOCKED = 75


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
    tmp = f"{path}.{os.getpid()}.tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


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
    base = hint if hint else BASE_WAIT * (2 ** attempt)
    return base * (1 + random.random() * 0.5)


def log_call(caller, args):
    """One calls.tsv row; used by tools/gh-shim/gh (#820)."""
    _append(CALLS_LOG, f"{int(time.time())}\t{caller}\t{' '.join(args[:2])}")


def run(argv, timeout=60, caller=None):
    """argv = [gh, ...]. Returns subprocess.CompletedProcess (text)."""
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
        log_call(caller, argv[1:3])
        # GH_SHIM_SKIP: this row is logged; tools/gh-shim/gh must not add another (#820)
        r = subprocess.run(argv, capture_output=True, text=True, timeout=timeout,
                           env=dict(os.environ, GH_SHIM_SKIP="1"))
        out = r.stderr or ""  # stderr only: a card body in stdout may quote the limit
        if r.returncode == 0 or not is_secondary(out):
            return r
        w = min(wait_for(attempt, retry_after(out)), cap)
        _append(HIT_LOG, f"{int(time.time())}\t{caller}\t{' '.join(argv[1:3])}")
        try:
            if ENABLED:
                os.makedirs(DIR, exist_ok=True)
                with open(BLOCK_FILE, "w") as f:
                    f.write(str(time.time() + w))
        except OSError:
            pass
        # the loop top sleeps out the block we just wrote
    return r
