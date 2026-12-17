#!/usr/bin/python3 -I
"""trigger-role-agent: run a role agent when its inbox has news (#989,
phase 4 of #978).

Usage: trigger-role-agent.py NAME

Reads STATE_DIR/roles/NAME/inbox.jsonl (written by the watcher) and
picks the entries that are not triaged yet. Then, in order:
  1. nothing new: exit 0, no output;
  2. STATE_DIR/STOP-ALL exists: skip;
  3. the last run started under the cooldown ago (stamp file last-run):
     skip. 30 min, except a role in ROLE_COOLDOWN: ux waits 7 days for a
     "weekly" entry and 1 day for a "deploy" entry (#1057); with several
     new entries the shortest wait counts;
  4. tools/usage-pace says lean or triage: log "pace MODE; skipping";
  5. write the stamp, run run-role-agent.py NAME with the new entries
     (JSON lines) on stdin, keep its stdout in last-output.json and pipe
     it to file-role-cards.py NAME (log "no filer yet" if that file
     does not exist yet, phase 5).
A runner that exits 3 means "skipped: RAM" (#1057): log it, give the
cooldown stamp back, leave the entries untriaged; the next tick retries.
Only when the runner exits 0 (and the filer, if present, too) the
entries are marked "triaged": TIME. inbox.jsonl is rewritten
atomically; triaged entries older than 7 days are dropped. A failure
leaves the entries untriaged; the next run after the cooldown retries.
For ux (#1066) an ok run also writes the "head" commit of the newest
new entry to STATE_DIR/ux-walk-last (atomic): that walk is done, so
file-ux-walk-card counts changes from there.
Exit 0 always, except 2 for a bad NAME or usage.
Env (tests): STATE_DIR, ROLE_RUNNER, ROLE_FILER (programs, default the
scripts next to this file), PACE_CMD (default tools/usage-pace; empty =
no pace check), TRIGGER_NOW (epoch).
"""
import json, os, re, subprocess, sys, tempfile, time
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
COOLDOWN = 30 * 60
DAY = 24 * 3600
# per role: entry "source" -> cooldown seconds (roles not listed: COOLDOWN)
ROLE_COOLDOWN = {"ux": {"weekly": 7 * DAY, "deploy": 1 * DAY}}
RAM_SKIP = 3        # runner exit code: low RAM, not a failure
KEEP = 7 * DAY
STATE_DIR = os.environ.get("STATE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup")
PACE = os.environ.get("PACE_CMD", os.path.join(ROOT, "tools", "usage-pace"))
NAME_RE = re.compile(r"[a-z0-9][a-z0-9-]*")


def log(msg):
    print(f"{datetime.now():%F %T} trigger-role-agent: {msg}", flush=True)


def now():
    return float(os.environ.get("TRIGGER_NOW") or time.time())


def iso(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%FT%TZ")


def parse_iso(s):
    try:
        return datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=timezone.utc).timestamp()
    except (ValueError, TypeError):
        return None


def read_lines(path):
    """[(raw line, entry dict or None)]; a missing file is empty."""
    try:
        with open(path, encoding="utf-8") as f:
            raw = [x.rstrip("\n") for x in f if x.strip()]
    except FileNotFoundError:
        return []
    out = []
    for x in raw:
        try:
            e = json.loads(x)
        except ValueError:
            e = None
        out.append((x, e if isinstance(e, dict) else None))
    return out


def pace_mode():
    """First word of tools/usage-pace; "" when off or failing (fail open)."""
    if not PACE:
        return ""
    try:
        r = subprocess.run([PACE], capture_output=True, text=True,
                           timeout=10)
    except (OSError, subprocess.SubprocessError):
        return ""
    words = (r.stdout.strip().splitlines() or [""])[0].split()
    return words[0] if words else ""


def write_atomic(path, text):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def mark_triaged(inbox, ids, t):
    """Re-read the inbox (the watcher may have appended meanwhile), mark
    the entries with run_id in IDS, drop triaged ones older than 7 days."""
    out = []
    for raw, e in read_lines(inbox):
        if e is None:
            out.append(raw)         # never lose a line we do not understand
            continue
        if not e.get("triaged") and e.get("run_id") in ids:
            e["triaged"] = iso(t)
        done = e.get("triaged")
        if done:
            ts = parse_iso(done)
            if ts is not None and t - ts > KEEP:
                continue
        out.append(json.dumps(e, ensure_ascii=True))
    write_atomic(inbox, "".join(x + "\n" for x in out))


def cooldown_for(name, entries):
    """Seconds to wait since the last run: the shortest wait of the new
    entries (any one of them may start a run)."""
    table = ROLE_COOLDOWN.get(name)
    if not table:
        return COOLDOWN
    return min(table.get(e.get("source"), COOLDOWN) for e in entries)


def record_walk(name, new):
    """ux, run ok: the newest entry's head commit is the last walk."""
    if name != "ux":
        return
    heads = [e.get("head") for _, e in new
             if isinstance(e.get("head"), str)
             and re.fullmatch(r"[0-9a-f]{40}", e["head"])]
    if heads:
        write_atomic(os.path.join(STATE_DIR, "ux-walk-last"), heads[-1] + "\n")
        log(f"last walk is now {heads[-1][:8]}")


def run_chain(name, text, d):
    """Runner, then filer. True when the entries may be marked; "ram"
    when the runner skipped for low RAM."""
    runner = os.environ.get("ROLE_RUNNER") or os.path.join(
        HERE, "run-role-agent.py")
    cmd = [runner] if os.environ.get("ROLE_RUNNER") else [
        sys.executable, "-I", runner]
    r = subprocess.run(cmd + [name], input=text, capture_output=True,
                       text=True, timeout=1200)
    if r.returncode == RAM_SKIP:
        log("skipped: RAM; entries stay untriaged, next tick retries")
        return "ram"
    if r.returncode:
        log(f"runner failed rc={r.returncode}: "
            f"{r.stderr.strip()[-200:]}; entries stay untriaged")
        return False
    write_atomic(os.path.join(d, "last-output.json"), r.stdout)
    filer = os.environ.get("ROLE_FILER") or os.path.join(
        HERE, "file-role-cards.py")
    if not os.path.exists(filer):
        log("no filer yet; output kept in last-output.json")
        return True
    cmd = [filer] if os.environ.get("ROLE_FILER") else [
        sys.executable, "-I", filer]
    f = subprocess.run(cmd + [name], input=r.stdout, capture_output=True,
                       text=True, timeout=300)
    if f.returncode:
        log(f"filer failed rc={f.returncode}: "
            f"{f.stderr.strip()[-200:]}; entries stay untriaged")
        return False
    return True


def main(argv):
    if len(argv) != 1 or not NAME_RE.fullmatch(argv[0]):
        print("Usage: trigger-role-agent.py NAME", file=sys.stderr)
        return 2
    name = argv[0]
    d = os.path.join(STATE_DIR, "roles", name)
    inbox, stamp = os.path.join(d, "inbox.jsonl"), os.path.join(d, "last-run")
    new = [(raw, e) for raw, e in read_lines(inbox)
           if e is not None and not e.get("triaged")]
    if not new:
        return 0
    if os.path.exists(os.path.join(STATE_DIR, "STOP-ALL")):
        log("STOP-ALL set; skipping")
        return 0
    t = now()
    try:
        with open(stamp, encoding="utf-8") as f:
            last = float(f.read().strip())
    except (OSError, ValueError):
        last = None
    cd = cooldown_for(name, [e for _, e in new])
    if last is not None and t - last < cd:
        log(f"cooldown: last run {int((t - last) / 60)} min ago "
            f"(wait {int(cd / 60)} min); skipping")
        return 0
    mode = pace_mode()
    if mode in ("lean", "triage"):
        log(f"pace {mode}; skipping")
        return 0
    write_atomic(stamp, f"{t:.0f}\n")   # cooldown counts failed runs too
    ids = {e["run_id"] for _, e in new if e.get("run_id") is not None}
    log(f"{len(new)} new entr{'y' if len(new) == 1 else 'ies'}; running")
    try:
        ok = run_chain(name, "".join(raw + "\n" for raw, _ in new), d)
    except (OSError, subprocess.SubprocessError) as e:
        log(f"error: {e}; entries stay untriaged")
        return 0
    if ok == "ram":
        if last is None:
            os.remove(stamp)
        else:
            write_atomic(stamp, f"{last:.0f}\n")
        return 0
    if ok:
        mark_triaged(inbox, ids, t)
        record_walk(name, new)
        log(f"marked {len(ids)} triaged")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
