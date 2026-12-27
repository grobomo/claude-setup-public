#!/usr/bin/env python3
"""Limiter (rebuild Phase 4-9, #1786): may this run start now?

decide(request, state) -> (verdict, reason, pains); admit() drops the pains.
verdict is "admit", "wait" (try again later, normal) or "refuse" (broken
setup). A pure function: readers below gather `state`, nothing here sleeps.

state keys (None means "could not read"):
  slots            parsed slots.json or None   unreadable: REFUSE (fail-closed)
  live             runs holding a slot now
  mem_kb           MemAvailable                None: admit + pain (fail-open;
                                               the run's own scope still caps it)
  gh_remaining     API calls left, None, or "off" (not checked)
                                               None: admit + pain (writes retry
                                               from the outbox)
  usage_wait_until epoch the usage limit resets, or None
  now              epoch
Usage has no gate and no reserve (decision 0072): a run that hit the limit
sets usage_wait_until (usage_hit), nothing is held back before that.
A refusal while quota is left raises pain; a refusal is never silent.
Replies first: order() (kind reply or role secretary, LY #3278). `limiter.py check` is what run-scenario calls: a
scenario takes a slot like any run. Stdlib only.

usage: limiter.py check [--state-dir DIR] [--pid PID]   exit 0 admit, 75 wait, 1 refuse
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
SLOTS_FILE = os.path.join(HERE, "slots.json")
GH_TTL = 60  # seconds a rate-limit answer is reused


def decide(request, state):
    pains = []
    now = state.get("now") or time.time()
    until = state.get("usage_wait_until")
    usage_wait = until is not None and until > now
    cfg = state.get("slots")
    if not isinstance(cfg, dict) or not cfg.get("slots"):
        if not usage_wait:  # quota is left: the setup is broken, say so
            pains.append(("limiter.refused", "limiter refused a run with quota left: slots.json missing or unreadable"))
        return "refuse", "slots.json missing or unreadable", pains
    if usage_wait:
        return "wait", "out of usage until " + hhmm(until), pains
    if state.get("live", 0) >= len(cfg["slots"]):
        return "wait", "no free slot (%d of %d busy)" % (state.get("live", 0), len(cfg["slots"])), pains
    mem = state.get("mem_kb")
    if mem is None:
        pains.append(("limiter.ram_unreadable", "limiter could not read MemAvailable; admitted"))
    elif mem < cfg.get("ram_floor_mb", 0) * 1024:
        return "wait", "free RAM %d MB under the floor %d MB" % (mem // 1024, cfg["ram_floor_mb"]), pains
    gh = state.get("gh_remaining", "off")
    if gh is None:
        pains.append(("limiter.gh_unreadable", "limiter could not read the GitHub rate limit; admitted"))
    elif gh != "off" and gh < cfg.get("gh_floor", 0):
        return "wait", "GitHub rate limit low (%d left)" % gh, pains
    return "admit", "", pains


def admit(request, state):
    v, why, _ = decide(request, state)
    return v, why


def hhmm(epoch):
    return time.strftime("%H:%M UTC", time.gmtime(epoch))


_LABELS = {"P0": 3, "P1": 2, "P2": 1, "P3": 0}


def prio(v):
    """Payload priority as a number, higher first: an int (or digit string)
    as is, P0-P3 as 3-0, anything else (None, 'x') 0 (#3483)."""
    if isinstance(v, bool):
        return 0
    if isinstance(v, int):
        return v
    if isinstance(v, str):
        v = v.strip()
        if v.upper() in _LABELS:
            return _LABELS[v.upper()]
        if v.lstrip("-").isdigit():
            return int(v)
    return 0


def order(tasks):
    """Reply tasks first (payload kind reply, or role secretary: LY, #3278),
    then priority, then deadline, then age."""
    def key(t):
        p = t.get("payload") or {}
        return (0 if p.get("kind") == "reply" or p.get("role") == "secretary" else 1, -prio(p.get("priority")),
                t.get("deadline") or float("inf"), t.get("created_at", 0))
    return sorted(tasks, key=key)


def usage_hit(reset_at, last_notice, cfg, now):
    """A run failed on the usage limit. Returns (wait_until, notice text or None,
    notice key to store). One notice per reset: the same key gives None."""
    if reset_at is None:
        key, text = "unknown", "Out of usage, reset time unknown"
        wait_until = now + cfg.get("usage_unknown_wait_s", 3600)
    else:
        key, text = str(int(reset_at)), "Out of usage until " + hhmm(reset_at)
        wait_until = reset_at
    return wait_until, (None if key == last_notice else text), key


def read_slots(path=SLOTS_FILE):
    try:
        with open(path) as f:
            cfg = json.load(f)
        return cfg if isinstance(cfg, dict) and isinstance(cfg.get("slots"), list) else None
    except (OSError, ValueError):
        return None


def read_mem_kb(path="/proc/meminfo"):
    try:
        with open(path) as f:
            for line in f:
                if line.startswith("MemAvailable:"):
                    return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        pass
    return None


def read_gh_remaining(run, cache, now):
    """`run()` returns the `gh api rate_limit` JSON text or raises. Cached 60 s."""
    if cache.get("at") is not None and now - cache["at"] < GH_TTL:
        return cache["value"]
    try:
        value = int(json.loads(run())["resources"]["core"]["remaining"])
    except (OSError, ValueError, KeyError, TypeError):
        value = None
    cache.update(at=now, value=value)
    return value


def read_usage_wait(state_dir):
    try:
        with open(os.path.join(state_dir, "usage.json")) as f:
            return float(json.load(f)["wait_until"])
    except (OSError, ValueError, KeyError, TypeError):
        return None  # no file is the normal case; unreadable fails open (0072: no gate)


def live_runs(state_dir):
    """Runs holding a slot: pid files in running/ (dispatcher) and slots/
    (scenarios) whose process is alive."""
    n = 0
    for sub in ("running", "slots"):
        d = os.path.join(state_dir, sub)
        for name in os.listdir(d) if os.path.isdir(d) else []:
            try:
                with open(os.path.join(d, name)) as f:
                    os.kill(int(f.read().split()[0]), 0)
                n += 1
            except PermissionError:
                n += 1
            except (OSError, ValueError, IndexError):
                pass
    return n


def gather(state_dir, slots_file=SLOTS_FILE, gh_run=None, gh_cache=None, now=None):
    now = now or time.time()
    gh = "off" if gh_run is None else read_gh_remaining(gh_run, gh_cache if gh_cache is not None else {}, now)
    return {"slots": read_slots(slots_file), "live": live_runs(state_dir), "mem_kb": read_mem_kb(),
            "gh_remaining": gh, "usage_wait_until": read_usage_wait(state_dir), "now": now}


def default_state_dir():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                        "claude-runner")


def main(argv):
    if not argv or argv[0] != "check":
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    sd = default_state_dir()
    pid = None
    rest = argv[1:]
    while rest:
        if rest[0] == "--state-dir" and len(rest) > 1:
            sd, rest = rest[1], rest[2:]
        elif rest[0] == "--pid" and len(rest) > 1:
            pid, rest = rest[1], rest[2:]
        else:
            print("limiter: bad argument %s" % rest[0], file=sys.stderr)
            return 2
    v, why, pains = decide({"kind": "scenario"}, gather(sd))
    for _, text in pains:
        print("limiter: " + text, file=sys.stderr)
    if v == "admit" and pid:  # take the slot: a pid file that dies with its process
        os.makedirs(os.path.join(sd, "slots"), exist_ok=True)
        with open(os.path.join(sd, "slots", "scenario-%s.pid" % pid), "w") as f:  # plain-write: one small file
            f.write(pid + "\n")
    print("%s%s" % (v, ": " + why if why else ""))
    return {"admit": 0, "wait": 75}.get(v, 1)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
