#!/usr/bin/env python3
"""P0 step picker (#3547, part of #1728): one different free delegate
step key per standby worker.

  python3 -I p0_step.py pick --workers w1,w2,w3 [--feed F] [--claims F]
                             [--ticks F] [--main-log F]

Prints one "WORKER KEY" line per worker that got a key, and records
each claim in the claims file (JSON lines {key, worker, t}).
A worker named N times gets up to N keys, one claim row each
(#3787: route-start --split asks for several keys this way).
Keys marked "priority": "user" (tools/delegate --priority user,
#3868) are handed out first; else feed order.
A key is free when it is a delegate row of the planner feed and:
  - no claim younger than P0_STEP_LEASE_S (default 3600) holds it,
  - no other feed row (title or fact) names it,
  - --main-log F (commit subjects of main, one per line) does not
    name it (#3578),
  - no posted row of planner-ticks.jsonl younger than
    PLANNER_POSTED_HOLD_S (default 3600, #3751) holds it, and it
    has fewer than 2 posted rows (a key posted once with no card
    since is offered again after the hold; a row with no "t"
    counts as new),
  - it was claimed fewer than P0_STEP_MAX_CLAIMS times (default 2,
    #3735): a key claimed that often and never posted is retired
    ("p0_step: KEY retired after N claims" on stderr). The counts
    live in CLAIMS.counts (JSON {key: n}), so the claims file keeps
    its format.
    dl-f956ce9d (part of #1728): a retired key leaves a record. The
    first time pick sees it retired it appends one row {key, kind,
    claims, priority, t} to CLAIMS.retired (JSON lines, never
    rewritten); tools/worker-alarm reads it and raises RETIRED-KEY,
    so the manager wake sees it. A key marked "priority": "user" is
    never retired, but #4293: after N claims with no post it is
    held out of supply and one kind "user-flag" row (key, claims) is
    written to the same file (RETIRED-KEY alarm); it needs a card.
    The key rejoins when a card, a commit or a post names it, or
    after `reset`.
Expired claims are dropped when the file is rewritten, so a key is
never in the claims file twice. The whole read-pick-write runs under
an flock on CLAIMS.lock, so runs started together never share a key.

  python3 -I p0_step.py free [--feed F] [--claims F] [--ticks F]
                             [--main-log F]

prints every free key, one per line, by the same rules but read-only:
no lock, no claim, no count is written (#3737: the split back-off
asks it whether a step is waiting).
  python3 -I p0_step.py hold --open N,M [--hold KEY:N,M ...]
                             [--claims F]

#4247: a split run that skips its key because open work (cards N, M)
already changes the same files did not use the claim. Each --hold
gives the claim back (count - 1, never below 0) and keeps KEY out of
pick and free while any of its cards is in --open (the open card
numbers now). Holds live in CLAIMS.holds (JSON {key: [cards]}); every
hold call drops the holds none of whose cards is open, so the key
rejoins supply once that work closes. A skip that names no open card
is never passed here, so it still counts.

  python3 -I p0_step.py reset [--feed F] [--claims F] [--main-log F]
                              [--titles F]

#4247 one-shot: sets the count of each retired key (count >= MAX) to
0 when no open card title (--titles F, one per line), other feed row
or main commit names it, and prints those keys.
No free key: prints nothing, exit 0. Bad usage: exit 2. Stdlib only.
Defaults come from env P0_STEP_FEED, P0_STEP_CLAIMS, P0_STEP_TICKS.
"""
import argparse
import fcntl
import json
import os
import re
import sys
import time


def read_jsonl(path):
    rows = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    r = json.loads(line)
                except ValueError:
                    continue
                if isinstance(r, dict):
                    rows.append(r)
    except OSError:
        pass
    return rows


def posted_hold_s():
    try:
        return float(os.environ.get("PLANNER_POSTED_HOLD_S", "3600"))
    except ValueError:
        return 3600.0


def posted_keys(ticks, now=None, hold=None):
    """Held keys: posted 2+ times, or posted less than hold s ago."""
    now = time.time() if now is None else now
    hold = posted_hold_s() if hold is None else hold
    count, newest = {}, {}
    for r in read_jsonl(ticks):
        if r.get("result") == "posted":
            t = r.get("t")
            t = t if isinstance(t, (int, float)) else now
            for k in {str(k) for k in r.get("keys") or []}:
                count[k] = count.get(k, 0) + 1
                newest[k] = max(newest.get(k, t), t)
    return {k for k in count if count[k] >= 2 or now - newest[k] < hold}


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            v = json.load(f)
        return v if isinstance(v, dict) else {}
    except (OSError, ValueError):
        return {}


def write_json(path, v):
    tmp = path + ".tmp.%d" % os.getpid()
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(v, f)
    os.replace(tmp, path)


def held_keys(claims):
    """#4247: keys a split skipped on overlap with open cards."""
    return {k for k, v in read_json(claims + ".holds").items()
            if isinstance(v, list) and v}


def hold(claims, open_cards, holds):
    """#4247: under the claims lock, drop holds with no open card, then
    for each (key, cards) with an open card: count - 1, hold the key."""
    with open(claims + ".lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        cur = {k: [c for c in v if isinstance(c, int)]
               for k, v in read_json(claims + ".holds").items()
               if isinstance(v, list)}
        cur = {k: v for k, v in cur.items() if set(v) & open_cards}
        counts = read_json(claims + ".counts")
        out = []
        for k, cards in holds:
            cards = [c for c in cards if c in open_cards]
            if not cards:
                continue
            if isinstance(counts.get(k), int) and counts[k] > 0:
                counts[k] -= 1
            cur[k] = sorted(set(cur.get(k, [])) | set(cards))
            out.append(k)
        write_json(claims + ".counts", counts)
        write_json(claims + ".holds", cur)
        fcntl.flock(lock, fcntl.LOCK_UN)
    return out


def reset(feed, claims, main_log, titles, max_claims):
    """#4247 one-shot: retired keys no open card, feed row or main
    commit names go back to count 0."""
    rows = read_jsonl(feed)
    named = " ".join(str(r.get("title", "")) + " " + str(r.get("fact", ""))
                     for r in rows if r.get("kind") != "delegate")
    for path in (main_log, titles):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                named += " " + f.read()
        except OSError:
            pass
    out = []
    with open(claims + ".lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        counts = read_json(claims + ".counts")
        for k, n in sorted(counts.items()):
            if isinstance(n, int) and n >= max_claims and k not in named:
                counts[k] = 0
                out.append(k)
        write_json(claims + ".counts", counts)
        fcntl.flock(lock, fcntl.LOCK_UN)
    return out


def record_retired(path, key, kind, claims, priority, now):
    """dl-f956ce9d: one row per retired key (kind "retired"), one per
    user key at the limit (kind "user-flag", #4293).
    Append-only; a retired key already in the file is not written
    again (same key, kind and count; a user-flag: same key and kind), so a key retired for days is one
    row, not one per pick."""
    if any(r.get("key") == key and r.get("kind") == kind and
           (kind == "user-flag" or r.get("claims") == claims)
           for r in read_jsonl(path)):
        return
    row = {"key": key, "kind": kind, "claims": claims,
           "priority": priority, "t": int(now)}
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(row) + "\n")


PATH_RE = re.compile(r"[\w.-]+(?:/[\w.-]+)+\.\w+")


def named_paths(rows):
    """#4309: repo paths (a/b.ext) named in a key's delegate rows."""
    out = {}
    for r in rows:
        if r.get("kind") == "delegate" and r.get("key"):
            txt = " ".join(str(r.get(f, "")) for f in ("title", "fact"))
            out.setdefault(r["key"], set()).update(PATH_RE.findall(txt))
    return out


def pick(workers, feed, claims, ticks, lease, now, main_log="",
         max_claims=2, write=True):
    """write=False (#3737): return the free keys, touch no file."""
    rows = read_jsonl(feed)
    keys = []
    for r in rows:
        k = r.get("key")
        if r.get("kind") == "delegate" and k and k not in keys:
            keys.append(k)
    # #3868: priority user keys first, else feed order (stable sort)
    pri = {r.get("key") for r in rows if r.get("kind") == "delegate"
           and r.get("priority") == "user"}
    keys.sort(key=lambda k: k not in pri)
    others = " ".join(str(r.get("title", "")) + " " + str(r.get("fact", ""))
                      for r in rows if r.get("kind") != "delegate")
    posted = posted_keys(ticks, now) | held_keys(claims)
    try:
        with open(main_log, encoding="utf-8", errors="replace") as f:
            log = f.read()
    except OSError:
        log = ""
    lock = open(claims + ".lock", "a") if write else None
    if lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
    try:
        live = [c for c in read_jsonl(claims)
                if isinstance(c.get("t"), (int, float))
                and now - c["t"] < lease]
        taken = {c.get("key") for c in live}
        counts = {}
        try:
            with open(claims + ".counts", encoding="utf-8") as f:
                c = json.load(f)
            if isinstance(c, dict):
                counts = {k: n for k, n in c.items()
                          if isinstance(n, int) and k in keys}
        except (OSError, ValueError):
            pass
        free = []
        for k in keys:
            if (k in taken or k in posted or k in others or k in log):
                continue
            if counts.get(k, 0) >= max_claims:
                if k in pri:
                    # #4293: a user key claimed past the limit with no
                    # post is flagged and held back, not re-offered
                    print("p0_step: %s user key needs a card after %d "
                          "claims" % (k, counts[k]), file=sys.stderr)
                    if write:
                        record_retired(claims + ".retired", k,
                                       "user-flag", counts[k], "user", now)
                    continue
                else:
                    print("p0_step: %s retired after %d claims"
                          % (k, counts[k]), file=sys.stderr)
                    if write:
                        record_retired(claims + ".retired", k, "retired",
                                       counts[k], "", now)
                    continue
            free.append(k)
        if not write:
            return free
        # #4309: one split run never gets two keys that name the same
        # file; the later key keeps its count and waits for a later run
        paths, used, chosen = named_paths(rows), set(), []
        for k in free:
            if len(chosen) >= len(workers):
                break
            if paths.get(k, set()) & used:
                continue
            used |= paths.get(k, set())
            chosen.append(k)
        out = []
        for w, k in zip(workers, chosen):
            counts[k] = counts.get(k, 0) + 1
            live.append({"key": k, "worker": w, "t": int(now)})
            out.append((w, k))
        tmp = claims + ".tmp.%d" % os.getpid()
        with open(tmp, "w", encoding="utf-8") as f:
            for c in live:
                f.write(json.dumps(c) + "\n")
        os.replace(tmp, claims)
        tmp = claims + ".counts.tmp.%d" % os.getpid()
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(counts, f)
        os.replace(tmp, claims + ".counts")
    finally:
        if lock:
            fcntl.flock(lock, fcntl.LOCK_UN)
            lock.close()
    return out


def main(argv):
    ap = argparse.ArgumentParser(prog="p0_step.py")
    ap.add_argument("cmd", choices=["pick", "free", "hold", "reset"])
    ap.add_argument("--open", default="")
    ap.add_argument("--hold", action="append", default=[])
    ap.add_argument("--titles", default="")
    ap.add_argument("--workers", default="")
    ap.add_argument("--feed", default=os.environ.get("P0_STEP_FEED"))
    ap.add_argument("--claims", default=os.environ.get("P0_STEP_CLAIMS"))
    ap.add_argument("--ticks", default=os.environ.get("P0_STEP_TICKS", ""))
    ap.add_argument("--main-log", default="")
    a = ap.parse_args(argv)
    if not a.claims or (not a.feed and a.cmd != "hold"):
        print("need --feed and --claims (or P0_STEP_FEED/_CLAIMS)",
              file=sys.stderr)
        return 2
    try:
        lease = float(os.environ.get("P0_STEP_LEASE_S", "3600"))
    except ValueError:
        lease = 3600.0
    try:
        mx = int(os.environ.get("P0_STEP_MAX_CLAIMS", "2"))
    except ValueError:
        mx = 2
    if a.cmd == "hold":
        try:
            opn = {int(x) for x in a.open.split(",") if x}
            hs = []
            for h in a.hold:
                k, _, cs = h.partition(":")
                hs.append((k, [int(x) for x in cs.split(",") if x]))
        except ValueError:
            print("hold: --open N,M and --hold KEY:N,M", file=sys.stderr)
            return 2
        for k in hold(a.claims, opn, hs):
            print("held", k)
        return 0
    if a.cmd == "reset":
        for k in reset(a.feed, a.claims, a.main_log, a.titles, mx):
            print("reset", k)
        return 0
    if a.cmd == "free":
        for k in pick([], a.feed, a.claims, a.ticks, lease, time.time(),
                      a.main_log, mx, write=False):
            print(k)
        return 0
    workers = [w for w in a.workers.split(",") if w]
    if not workers:
        print("pick needs --workers", file=sys.stderr)
        return 2
    for w, k in pick(workers, a.feed, a.claims, a.ticks, lease, time.time(),
                       a.main_log, mx):
        print(w, k)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
