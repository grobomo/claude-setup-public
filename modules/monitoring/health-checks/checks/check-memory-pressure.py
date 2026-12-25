#!/usr/bin/env python3
"""check-memory-pressure.py [FULL_AVG60] (#638, phase C of #636).

Fail (exit 1, P1 card via run-health-checks) when memory is so tight
that work stalls or the kernel kills processes:
  - PSI memory "full" avg60 > FULL_AVG60 (default 25, percent of time
    all non-idle tasks were stalled on memory), or
  - an oom_kill or oom_group_kill count of a user slice went up since
    the last run.
The runner moves the card to Verify when the check passes again (#599).

Reads (man 5 proc, kernel Documentation/accounting/psi.rst and
admin-guide/cgroup-v2.rst):
  /proc/meminfo            MemAvailable
  /proc/pressure/memory    some/full avg10, avg60
  /proc/vmstat             pswpin (pages swapped in; delta per run)
  /sys/fs/cgroup/user.slice/user-UID.slice/memory.peak, memory.events
Each worker is a Unix user, so each has its own user-UID.slice (plan
more-workers.md). memory.events, not memory.events.local: oom_kill is
counted in the cgroup of the killed process (a scope below the slice),
so the slice's .local file stays 0 (seen on the reference server).

Counter deltas are kept in a state file. A slice whose counter went
down was restarted (worker stopped): delta = the new value. A slice not
seen last run is new: delta = its value. First run ever: baseline only.

Every run appends one JSON line (kind "memory-pressure") to
router-history.jsonl; it has no "workers" key, so the manager scorecard
(score-manager.py) skips it.

Fail-safe: a missing file (no PSI: kernel booted without psi=1; cgroup
v1; unreadable file) adds a warning, that part is skipped and never
alerts. Any unexpected error: one warning line, exit 0.

Output: first line is the reason (card text): numbers and slice names
only, no card titles or host names.

Master log (#2941, part of #1728): one line per slice whose OOM counter
went up: tools/master-log add resources resource.oom 2 SLICE TEXT.
Best effort: a missing or failing writer changes no exit code or output.
Env MASTER_LOG_CMD replaces the command (tests).

Test hooks (env): MEMINFO, PSI_MEMORY, VMSTAT, CGROUP_ROOT,
MEMPRESS_STATE, ROUTER_HISTORY, MEMPRESS_NOW.
"""
import glob
import json
import os
import subprocess
import sys
import time

E = os.environ.get
HOME_STATE = os.path.expanduser("~/.local/state/claude-setup")
COUNTERS = ("oom_kill", "oom_group_kill")
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.dirname(os.path.realpath(__file__))))))


def keyvals(path):
    """'name value' lines -> {name: int}; unparsable lines skipped."""
    out = {}
    with open(path, encoding="ascii", errors="replace") as f:
        for line in f:
            p = line.replace(":", " ").split()
            if len(p) >= 2 and p[1].isdigit():
                out[p[0]] = int(p[1])
    return out


def psi(path):
    """{'some': {'avg10': x, 'avg60': y}, 'full': {...}}."""
    out = {}
    with open(path, encoding="ascii") as f:
        for line in f:
            p = line.split()
            if p and p[0] in ("some", "full"):
                kv = dict(x.split("=", 1) for x in p[1:] if "=" in x)
                out[p[0]] = {k: float(kv[k]) for k in ("avg10", "avg60")}
    if "full" not in out:
        raise ValueError("no full line")
    return out


def delta(cur, prev, known):
    """Counter delta; a drop means the counter was reset (restart)."""
    if not known:
        return 0
    if prev is None or cur < prev:
        return cur
    return cur - prev


def measure(limit, state, warn):
    rec, alerts = {}, []
    try:
        mi = keyvals(E("MEMINFO") or "/proc/meminfo")
        rec["avail_mb"] = mi["MemAvailable"] // 1024
    except (OSError, KeyError) as e:
        warn.append(f"meminfo unreadable ({type(e).__name__})")
    try:
        p = psi(E("PSI_MEMORY") or "/proc/pressure/memory")
        rec["psi"] = p
        if p["full"]["avg60"] > limit:
            alerts.append(f"PSI full avg60 {p['full']['avg60']:g}>{limit:g}")
    except (OSError, ValueError, KeyError) as e:
        warn.append(f"no PSI ({type(e).__name__}), pressure not judged")
    known = bool(state)  # first run ever: baseline only
    new_state = {"slices": {}}
    try:
        sw = keyvals(E("VMSTAT") or "/proc/vmstat")["pswpin"]
        new_state["pswpin"] = sw
        rec["pswpin_delta"] = delta(sw, state.get("pswpin"), known)
    except (OSError, KeyError) as e:
        warn.append(f"vmstat unreadable ({type(e).__name__})")
        if "pswpin" in state:
            new_state["pswpin"] = state["pswpin"]
    root = E("CGROUP_ROOT") or "/sys/fs/cgroup"
    if not os.path.exists(os.path.join(root, "cgroup.controllers")):
        warn.append("no cgroup v2, slices not judged")
        new_state["slices"] = state.get("slices", {})
        return rec, alerts, new_state
    old = state.get("slices", {})
    rec["slices"] = {}
    for d in sorted(glob.glob(os.path.join(root, "user.slice", "user-*.slice"))):
        name = os.path.basename(d)
        try:
            ev = keyvals(os.path.join(d, "memory.events"))
        except OSError:
            warn.append(f"{name} events unreadable")
            if name in old:
                new_state["slices"][name] = old[name]
            continue
        s, ns = {}, {}
        for k in COUNTERS:
            cur = ev.get(k, 0)
            ns[k] = cur
            s[k] = delta(cur, old.get(name, {}).get(k), known)
            if s[k] > 0:
                alerts.append(f"{k} +{s[k]} {name}")
                rec.setdefault("_rises", {}).setdefault(name, []).append(
                    f"{k} {cur} (+{s[k]})")
        try:
            with open(os.path.join(d, "memory.peak"), encoding="ascii") as f:
                s["peak_mb"] = int(f.read().split()[0]) // 1048576
        except (OSError, ValueError, IndexError):
            pass  # memory.peak is kernel 5.19+; peak is log only
        new_state["slices"][name] = ns
        rec["slices"][name] = s
    return rec, alerts, new_state


def master_log(rises):
    """#2941: one resource.oom line per slice, best effort."""
    cmd = E("MASTER_LOG_CMD") or os.path.join(ROOT, "tools", "master-log")
    for name, parts in sorted(rises.items()):
        try:
            subprocess.run([cmd, "add", "resources", "resource.oom", "2",
                            name, "; ".join(parts)[:200]],
                           stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=20)
        except Exception:  # noqa: BLE001 -- logging is best effort
            pass


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w", encoding="ascii") as f:
        json.dump(obj, f)
    os.replace(path + ".tmp", path)


def main(argv):
    limit = float(argv[1]) if len(argv) > 1 else 25.0
    now = int(float(E("MEMPRESS_NOW") or time.time()))
    sp = E("MEMPRESS_STATE") or os.path.join(
        HOME_STATE, "health-checks", "memory-pressure.json")
    hp = E("ROUTER_HISTORY") or os.path.join(
        E("STATE_DIR") or HOME_STATE, "router-history.jsonl")
    warn = []
    try:
        with open(sp, encoding="ascii") as f:
            state = json.load(f)
        if not isinstance(state, dict):
            state = {}
    except (OSError, ValueError):
        state = {}
    rec, alerts, new_state = measure(limit, state, warn)
    master_log(rec.pop("_rises", {}))
    try:
        write_json(sp, new_state)
    except OSError as e:
        warn.append(f"state not saved ({type(e).__name__})")
    rec.update(kind="memory-pressure", time=now, alert=alerts, warn=warn)
    try:
        os.makedirs(os.path.dirname(hp), exist_ok=True)
        with open(hp, "a", encoding="ascii") as f:
            f.write(json.dumps(rec, sort_keys=True) + "\n")
    except OSError as e:
        warn.append(f"history not written ({type(e).__name__})")
    full = rec.get("psi", {}).get("full", {}).get("avg60")
    summary = (f"avail {rec.get('avail_mb', '?')} MB, full avg60 "
               f"{'?' if full is None else f'{full:g}'}, swapin "
               f"+{rec.get('pswpin_delta', '?')}")
    w = ("; warning: " + "; ".join(warn)) if warn else ""
    if alerts:
        print("memory pressure: " + "; ".join(alerts) + f" ({summary})")
        return 1
    print(f"memory ok: {summary}{w}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as e:  # fail-safe: never a card from a bug here
        print(f"memory check warning: {type(e).__name__}: {e}"[:200])
        sys.exit(0)
