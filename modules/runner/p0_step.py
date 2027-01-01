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
  python3 -I p0_step.py uncarded [--feed F] [--claims F] [--main-log F]

#4447 (part of #1728): prints how many user keys are older than
P0_STEP_USER_AGE_H (1, #4797; was 12) h, or at the claim limit, with no card (the
scorecard line). With env P0_STEP_BOARD set (route-start sets it to
tools/board), `file-cards` (#4488: not `pick`; route-start runs it as a
detached child after pick returned, so a slow board never delays the
keys) files one Queued card per such key through
`board add` (after the claims lock is released), titled "KEY: request",
so the router hands it to a worker and the manager is not the path.
Never two cards for a key: a card whose title names the key (open or
closed; P0_STEP_TITLES_CMD, default gh issue list), a main commit, a
feed row or CLAIMS.carded (JSON {key: t}, written after the card) skips
it. #4514: so does a card body naming the key (one gh body search per
key, P0_STEP_BODY_CMD in tests; the key is then written to carded and
leaves the #4293 hold). Titles or search failed: nothing is filed.
No free key: prints nothing, exit 0. Bad usage: exit 2. Stdlib only.
Defaults come from env P0_STEP_FEED, P0_STEP_CLAIMS, P0_STEP_TICKS.
"""
import argparse
import fcntl
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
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


def hold(claims, open_cards, holds, p0_cards=None):
    """#4247: under the claims lock, drop holds with no open card, then
    for each (key, cards) with an open card: count - 1, hold the key.
    #4784: p0_cards (a set while a P0 is on) keeps only cards that are
    part of the P0: P0 supply never waits on non-P0 work."""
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
            if p0_cards is not None:
                for c in cards:
                    if c not in p0_cards:
                        flog("%s not held: card %d is not P0" % (k, c))
                cards = [c for c in cards if c in p0_cards]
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


SUPPLY_RE = re.compile(r"p0-support:|start-planner-run|p0_step\.py|"
                       r"route-cards-to-workers|route-start|check-claims")


def supply_keys(rows):
    """#4578: keys whose delegate rows carry the tag p0-support: or
    name a part of the planner/router supply chain."""
    return {r["key"] for r in rows
            if r.get("kind") == "delegate" and r.get("key") and
            SUPPLY_RE.search(" ".join(str(r.get(f, ""))
                                      for f in ("title", "fact")))}


def pick(workers, feed, claims, ticks, lease, now, main_log="",
         max_claims=2, write=True):
    """write=False (#3737): return the free keys, touch no file."""
    rows = read_jsonl(feed)
    keys = []
    for r in rows:
        k = r.get("key")
        if r.get("kind") == "delegate" and k and k not in keys:
            keys.append(k)
    # #3868, #4578: three stable bands: user keys, supply keys, rest
    pri = {r.get("key") for r in rows if r.get("kind") == "delegate"
           and r.get("priority") == "user"}
    sup = supply_keys(rows)
    keys.sort(key=lambda k: 0 if k in pri else 1 if k in sup else 2)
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
        carded = read_json(claims + ".carded")
        free = []
        for k in keys:
            # #4514: a carded user key (filed, or named by a card body)
            # leaves the #4293 hold: no user-flag row
            if k in pri and k in carded and counts.get(k, 0) >= max_claims:
                continue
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


def user_age_s():
    try:
        return float(os.environ.get("P0_STEP_USER_AGE_H", "1")) * 3600
    except ValueError:
        return 3600.0


def title_repos():
    """#4488: the repos whose card titles count: board repo, plus the
    manager repo when it differs. [] when no repo is known."""
    sys.path.insert(0, os.path.join(os.path.dirname(
        os.path.abspath(__file__)), "..", "..", "tools"))
    import board_repo
    out = []
    for r in (board_repo.board_repo(), board_repo.manager_repo()):
        if r and r not in out:
            out.append(r)
    return out


def titles_cmds():
    """#4488: the gh commands that list titles, one per repo (#4447 ran
    gh with no -R, so it read whatever repo the cwd named). With env
    P0_STEP_TITLES_CMD: just that. No known repo: [] (unreadable)."""
    cmd = os.environ.get("P0_STEP_TITLES_CMD")
    if cmd:
        return [cmd]
    gh = os.environ.get("GH") or "gh"
    return [shlex.quote(gh) + " issue list -R " + r + " --state all "
            "--limit 1000 --json title --jq .[].title"
            for r in title_repos()]


def titles_text():
    """#4447: all card titles (open and closed) of every repo; None when
    any is unreadable or no repo is known."""
    cmds = titles_cmds()
    if not cmds:
        return None
    text = ""
    for cmd in cmds:
        try:
            r = subprocess.run(shlex.split(cmd), capture_output=True,
                               text=True, timeout=60,
                               stdin=subprocess.DEVNULL)
        except (OSError, ValueError, subprocess.SubprocessError):
            return None
        if r.returncode != 0:
            return None
        text += r.stdout
    return text


def body_hit(key):
    """#4514: True when a card body (open or closed, any repo of
    title_repos) names KEY, False when none does, None when a search
    failed (the caller files nothing: fail closed). Env
    P0_STEP_BODY_CMD: a command that gets KEY as its last argument and
    prints one line per hit."""
    cmd = os.environ.get("P0_STEP_BODY_CMD")
    if cmd:
        cmds = [shlex.split(cmd) + [key]]
    else:
        gh = os.environ.get("GH") or "gh"
        cmds = [[gh, "issue", "list", "-R", r, "--state", "all",
                 "--limit", "1", "--search", '"%s" in:body' % key,
                 "--json", "number", "--jq", ".[].number"]
                for r in title_repos()]
        if not cmds:
            return None
    hit = False
    for c in cmds:
        try:
            r = subprocess.run(c, capture_output=True, text=True,
                               timeout=60, stdin=subprocess.DEVNULL)
        except (OSError, ValueError, subprocess.SubprocessError):
            return None
        if r.returncode != 0:
            return None
        hit = hit or bool(r.stdout.strip())
    return hit


def mark_carded(claims, key, now):
    """CLAIMS.carded[key] = seconds, or a text ("twin of KEY", #4741)."""
    with open(claims + ".lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        c = read_json(claims + ".carded")
        c[key] = now if isinstance(now, str) else int(now)
        write_json(claims + ".carded", c)
        fcntl.flock(lock, fcntl.LOCK_UN)


def cardless_user_keys(feed, claims, main_log, now, titles, max_claims):
    """#4447: [(key, request)] of user keys at the claim limit or older
    than P0_STEP_USER_AGE_H with no card, commit, other feed row or
    CLAIMS.carded entry naming them."""
    rows = read_jsonl(feed)
    first, req = {}, {}
    for r in rows:
        k = r.get("key")
        if (r.get("kind") == "delegate" and k and
                r.get("priority") == "user" and k not in first):
            t = r.get("t")
            first[k] = t if isinstance(t, (int, float)) else None
            req[k] = " ".join(str(r.get(x) or "").strip()
                              for x in ("title", "fact")).strip()
    # user-flag rows are the #4293 hold of the key itself, not a card
    others = [(r.get("key"), str(r.get("title", "")) + " " +
               str(r.get("fact", "")))
              for r in rows if r.get("kind") not in ("delegate", "user-flag")]
    try:
        with open(main_log, encoding="utf-8", errors="replace") as f:
            log_text = f.read()
    except OSError:
        log_text = ""
    counts = read_json(claims + ".counts")
    carded = read_json(claims + ".carded")
    out = []
    for k, t in first.items():
        n = counts.get(k)
        old = t is not None and now - t > user_age_s()
        if not (old or (isinstance(n, int) and n >= max_claims)):
            continue
        if k in carded or k in titles or k in log_text:
            continue
        if any(k in txt for rk, txt in others if rk != k):
            continue
        out.append((k, req[k]))
    return out


def cardless_retired_keys(feed, claims, main_log, titles, max_claims):
    """#4741: ([(key, request)] to file, [(key, twin)] to skip) for
    retired non-user keys (a CLAIMS.retired row of kind "retired") with
    no card title, card body (checked by the caller), commit, built-keys
    row or CLAIMS.carded entry naming them. A key whose request text
    equals that of an already carded key is a twin: skipped."""
    rows = read_jsonl(feed)
    req = {}
    for r in rows:
        k = r.get("key")
        if r.get("kind") == "delegate" and k and k not in req:
            req[k] = " ".join(str(r.get(x) or "").strip()
                              for x in ("title", "fact")).strip()
    others = [(r.get("key"), str(r.get("title", "")) + " " +
               str(r.get("fact", "")))
              for r in rows if r.get("kind") not in ("delegate", "user-flag")]
    try:
        with open(main_log, encoding="utf-8", errors="replace") as f:
            log_text = f.read()
    except OSError:
        log_text = ""
    built = ""
    try:
        with open(os.environ.get("P0_STEP_BUILT") or os.path.join(
                os.path.dirname(claims), "built-keys.txt"),
                encoding="utf-8", errors="replace") as f:
            built = f.read()
    except OSError:
        pass
    counts = read_json(claims + ".counts")
    carded = read_json(claims + ".carded")
    retired, seen = [], set()
    for r in read_jsonl(claims + ".retired"):
        k = r.get("key")
        if (r.get("kind") == "retired" and k and r.get("priority") != "user"
                and k not in seen):
            seen.add(k)
            retired.append(k)
    todo, twins = [], []
    for k in retired:
        n = counts.get(k)
        if not (isinstance(n, int) and n >= max_claims) or k not in req:
            continue
        if k in carded or k in titles or k in log_text or k in built:
            continue
        if any(k in txt for rk, txt in others if rk != k):
            continue
        twin = next((j for j in list(carded) + [x for x, _ in todo]
                     if j != k and req.get(j) and req[j] == req[k]), None)
        if twin:
            twins.append((k, twin))
        else:
            todo.append((k, req[k]))
    return todo, twins


def flog(msg):
    """#4624: one dated log line on stderr (the filer's log file), so a
    fail-open path is never silent."""
    print("%s p0_step: %s" % (time.strftime("%Y-%m-%dT%H:%M:%SZ",
          time.gmtime()), msg), file=sys.stderr)


FILED_MARK = "A user request held out of supply with no card (#4447"


def p0_label():
    """#4561: the label a filed card needs to be routed: p0-of-N while
    the router's P0 file (STATE_DIR/P0, read as read_p0 in
    tools/route-cards-to-workers) names card N, else worker-ok."""
    st = os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or
        os.path.expanduser("~/.local/state"), "claude-setup")
    try:
        with open(os.path.join(st, "P0")) as f:
            return "p0-of-%d" % int(json.load(f)["card"])
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        return "worker-ok"


def relabel_filed(label):
    """#4561: give the filer's own open cards (body has FILED_MARK) that
    have neither worker-ok nor a p0-of-N label LABEL, one gh edit and
    one log line each. Returns the numbers labeled; fail open."""
    sys.path.insert(0, os.path.join(os.path.dirname(
        os.path.abspath(__file__)), "..", "..", "tools"))
    import board_repo
    repo = board_repo.board_repo()
    if not repo:
        return []
    gh = os.environ.get("GH") or "gh"
    try:
        r = subprocess.run([gh, "issue", "list", "-R", repo, "--state",
                            "open", "--limit", "200", "--search",
                            '"held out of supply with no card" in:body',
                            "--json", "number,body,labels"],
                           capture_output=True, text=True, timeout=60,
                           stdin=subprocess.DEVNULL)
        cards = json.loads(r.stdout) if r.returncode == 0 else []
    except (OSError, ValueError, subprocess.SubprocessError):
        return []
    done = []
    for c in cards if isinstance(cards, list) else []:
        try:
            n = int(c["number"])
            names = [x.get("name", "") for x in c.get("labels") or []]
            body = str(c.get("body") or "")
        except (KeyError, TypeError, ValueError, AttributeError):
            continue
        if FILED_MARK not in body or "worker-ok" in names or any(
                x.startswith("p0-of-") for x in names):
            continue
        try:
            e = subprocess.run([gh, "issue", "edit", str(n), "-R", repo,
                                "--add-label", label],
                               capture_output=True, text=True, timeout=60,
                               stdin=subprocess.DEVNULL)
        except (OSError, ValueError, subprocess.SubprocessError):
            break
        if e.returncode == 0:
            print("p0_step: #%d labeled %s" % (n, label), file=sys.stderr)
            done.append(n)
    return done


def file_user_cards(feed, claims, main_log, now, max_claims, board):
    """#4447: one Queued card per cardless user key via `board add`.
    Returns the keys filed. Fail open (nothing filed on any error)."""
    titles = titles_text()
    if titles is None:
        flog("file-cards: card titles unreadable, filed nothing")
        return []
    done = []
    label = p0_label()
    todo = cardless_user_keys(feed, claims, main_log, now, titles,
                              max_claims)
    flog("file-cards: %d cardless user keys" % len(todo))
    # #4741: retired non-user keys get a card too; a twin is marked
    rtodo, twins = cardless_retired_keys(feed, claims, main_log, titles,
                                         max_claims)
    for k, twin in twins:
        mark_carded(claims, k, "twin of %s" % twin)
        flog("%s skipped: twin of carded %s" % (k, twin))
    todo = todo + rtodo
    for k, req in todo:
        # #4514: a card body that names the key is its card too
        hit = body_hit(k)
        if hit is None:
            flog("file-cards: body search failed for %s, stopped" % k)
            break
        if hit:
            mark_carded(claims, k, now)
            continue
        title = ("%s: %s" % (k, req))[:100].rstrip()
        body = ("A user request held out of supply with no card (#4447, "
                "part of #1728). Build it: %s\n\nWhy: planner draft %s\n"
                % (req, k))
        with tempfile.NamedTemporaryFile("w", suffix=".md",
                                         delete=False) as f:
            f.write(body)
        try:
            r = subprocess.run(shlex.split(board) + ["add", "Queued", title,
                               "-F", f.name, "--label", label],
                               capture_output=True,
                               text=True, timeout=120,
                               stdin=subprocess.DEVNULL)
        except (OSError, ValueError, subprocess.SubprocessError) as e:
            flog("file-cards: board add for %s raised %s, stopped" %
                 (k, type(e).__name__))
            break
        finally:
            os.unlink(f.name)
        if r.returncode != 0:
            flog("card for %s failed" % k)
            continue
        mark_carded(claims, k, now)
        flog("%s card filed" % k)
        done.append(k)
    return done


def main(argv):
    ap = argparse.ArgumentParser(prog="p0_step.py")
    ap.add_argument("cmd", choices=["pick", "free", "hold", "reset", "uncarded",
                                     "file-cards", "named"])
    ap.add_argument("--open", default="")
    ap.add_argument("--hold", action="append", default=[])
    ap.add_argument("--p0", default=None)
    ap.add_argument("--titles", default="")
    ap.add_argument("--workers", default="")
    ap.add_argument("--feed", default=os.environ.get("P0_STEP_FEED"))
    ap.add_argument("--claims", default=os.environ.get("P0_STEP_CLAIMS"))
    ap.add_argument("--ticks", default=os.environ.get("P0_STEP_TICKS", ""))
    ap.add_argument("--main-log", default="")
    ap.add_argument("--keys", default="")
    a = ap.parse_args(argv)
    if not a.claims or (not a.feed and a.cmd not in ("hold", "named")):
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
            p0 = (None if a.p0 is None else
                  {int(x) for x in a.p0.split(",") if x})
            hs = []
            for h in a.hold:
                k, _, cs = h.partition(":")
                hs.append((k, [int(x) for x in cs.split(",") if x]))
        except ValueError:
            print("hold: --open N,M, --p0 N,M and --hold KEY:N,M",
                  file=sys.stderr)
            return 2
        for k in hold(a.claims, opn, hs, p0):
            print("held", k)
        return 0
    if a.cmd == "reset":
        for k in reset(a.feed, a.claims, a.main_log, a.titles, mx):
            print("reset", k)
        return 0
    if a.cmd == "uncarded":
        t = titles_text()
        if t is None:
            print("no data")
            return 0
        print(len(cardless_user_keys(a.feed, a.claims, a.main_log,
                                     time.time(), t, mx)))
        return 0
    if a.cmd == "named":
        # #4624: of --keys K,K the ones a card title or body (any board
        # repo) or CLAIMS.carded names; a failed search names none.
        t = titles_text() or ""
        carded = read_json(a.claims + ".carded")
        for k in [x for x in a.keys.split(",") if x]:
            if k in t or k in carded or body_hit(k):
                print(k)
        return 0
    if a.cmd == "file-cards":
        board = os.environ.get("P0_STEP_BOARD")
        if not board:
            flog("file-cards: no P0_STEP_BOARD, filed nothing")
            return 0
        # #4488: own non-blocking lock: a second run exits at once
        with open(a.claims + ".filecards.lock", "a") as lk:
            try:
                fcntl.flock(lk, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError:
                flog("file-cards already running")
                return 0
            relabel_filed(p0_label())
            file_user_cards(a.feed, a.claims, a.main_log, time.time(), mx,
                            board)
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
