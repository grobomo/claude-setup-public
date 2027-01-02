#!/usr/bin/env python3
"""P0 support watch (card #4497, dl-73eea85d, decision 0318, part of #1728).
The manager does not build the P0; it supplies what P0 workers need. This
reads local files only (no gh) and checks each watch-list signal against
its threshold:
  fleet-busy    3 h busy average < 60% AND top idle cause p0-standby or
                none-startable, matched on its state part (text before the
                first "/"), so tools/measure-worker-busy sub-causes such as
                p0-standby/none-startable count (#4571)
                (STATE_DIR/fleet-busy.cache)
  planner-gap   newest planner tick older than 30 min
                ($PLANNER_STATE_DIR/planner-ticks.jsonl)
  approval-age  a card in Pending approval for 12 h, counted from its
                move into the column ("status_at" when the row has it,
                else "updated", the project item's updatedAt, which a
                Status move bumps) (BOARD_CARDS_CACHE, cards-v2.json).
                A cache older than 1 h is refreshed once with
                `board cards-json` (P0_BOARD_CMD, 60 s); if that fails, a
                stale cache gives no signal (#4613, RCA 0146)
A signal is covered when STATE_DIR/delegate.jsonl has a row (tools/delegate)
whose text contains "p0-support:SIGNAL" and is not done. A key no card
names yet is covered. Once the planner makes it a card, the key stays
covered only while an open card (not Done or Verify) naming it is within
an age cap (P0_CARD_MAX_H, default 24 h; age from "status_at", else
"updated"; a card with no readable time does not cover). Past the cap, or
with the card closed, the signal shows again, so a stale card does not
hide it (#4631, RCA 0152). Unreadable input means no signal (never a
false alarm).
usage: p0-support.py MODE
  --facts  SESSION FACTS lines: "- P0 support: KEY for SIGNAL (open Nm)" or
           "- P0 support: none for SIGNAL" + a Rule line; nothing when calm;
           appends one line per run to STATE_DIR/p0-support.log (#4571)
  --stop   exit 0 and print nothing when calm; else print the "none for"
           lines (the Stop hook blocks on them) and log one rule break
           "rule:p0-support" per signal per hour to manager-rules.log
  --key    the covering key(s), space separated, or "none" when a signal
           is over with no key, or nothing when calm (status line)
Never fails: any error prints nothing and exits 0."""
import json, os, subprocess, sys, time
from datetime import datetime

LOW, TICK_MAX_MIN, APPROVAL_MAX_H, CACHE_MAX_H = 60, 30, 12, 1
RETRY_MIN = 10  # #5211: gap between live board reads
CARD_MAX_H = 24  # #4631: default age cap of a card that covers its key
IDLE_CAUSES = ("p0-standby", "none-startable")
NOT_IDLE = ("busy", "no-data")


def sd():
    return os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")


def pdir():
    return os.environ.get("PLANNER_STATE_DIR") or os.path.expanduser("~/.local/state/planner-run")


def cards_path():
    return os.environ.get("BOARD_CARDS_CACHE") or os.path.join(
        os.environ.get("GH_LIMIT_DIR") or os.path.join(sd(), "gh-limit"), "cards-v2.json")


def rows(path):
    out = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for ln in f:
                try:
                    r = json.loads(ln)
                except ValueError:
                    continue
                if isinstance(r, dict):
                    out.append(r)
    except OSError:
        pass
    return out


def is_idle_cause(k):
    """#4571: the state part counts, so new router sub-causes need no edit."""
    return str(k).split("/", 1)[0] in IDLE_CAUSES


FLEET = {}  # last fleet() reading, for the --facts log line


def fleet(now):
    try:
        with open(os.path.join(sd(), "fleet-busy.cache"), encoding="utf-8") as f:
            data = json.loads(f.read())
        vals, cz = [], {}
        for r in data:
            if r.get("unreadable") or not isinstance(r.get("busy"), int):
                continue
            vals.append(r["busy"])
            for k, v in (r.get("causes") or {}).items():
                if k not in NOT_IDLE and isinstance(v, (int, float)):
                    cz[k] = cz.get(k, 0) + v
        if vals:
            FLEET.update(pct=round(sum(vals) / len(vals)), top=max(cz, key=cz.get) if cz else "-")
        if vals and cz and sum(vals) / len(vals) < LOW and is_idle_cause(max(cz, key=cz.get)):
            return "fleet busy under %d%%, top idle cause %s" % (LOW, max(cz, key=cz.get))
    except (OSError, ValueError, TypeError, AttributeError):
        pass
    return None


def planner(now):
    ts = [r["t"] for r in rows(os.path.join(pdir(), "planner-ticks.jsonl"))
          if isinstance(r.get("t"), (int, float)) and not isinstance(r.get("t"), bool)]
    if ts and now - max(ts) > TICK_MAX_MIN * 60:
        return "no planner tick for %d min" % ((now - max(ts)) // 60)
    return None


def fresh_cards(now):
    """Card rows from the cache; if it is older than CACHE_MAX_H, from a
    live `board cards-json` read instead (#4613). None: no fresh data."""
    p = cards_path()
    try:
        if now - os.path.getmtime(p) <= CACHE_MAX_H * 3600:
            with open(p, encoding="utf-8") as f:
                return json.load(f).get("items") or []
    except (OSError, ValueError, AttributeError):
        pass
    cmd = os.environ.get("P0_BOARD_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools", "board")
    # #5211: one live read per RETRY_MIN, good or bad. A failed read saves no
    # copy, so without this stamp every run retried it (132 calls an hour
    # while the limit was hit): a reader run twice makes zero board calls.
    stamp = os.path.join(sd(), "p0-support-board-read.stamp")
    good = os.path.join(sd(), "p0-support-board-read.json")
    try:
        in_gap = now - os.path.getmtime(stamp) < RETRY_MIN * 60
    except OSError:
        in_gap = False
    if in_gap:
        # inside the gap: reuse the last good read, else no retry
        try:
            if os.path.getmtime(good) >= os.path.getmtime(stamp):
                with open(good, encoding="utf-8") as f:
                    rows_ = json.load(f)
                if isinstance(rows_, list):
                    return rows_
        except (OSError, ValueError):
            pass
        return None
    try:
        os.makedirs(sd(), exist_ok=True)
        with open(stamp, "w"):  # plain-write: empty mtime stamp, no content
            pass
    except OSError:
        pass
    try:
        r = subprocess.run([cmd, "cards-json"], capture_output=True, text=True,
                           timeout=60, stdin=subprocess.DEVNULL)
        got = json.loads(r.stdout) if r.returncode == 0 else None
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    if not isinstance(got, list):
        return None
    try:  # keep the good read for the rest of the gap
        with open(good + ".tmp", "w", encoding="utf-8") as f:
            json.dump(got, f)
        os.replace(good + ".tmp", good)
    except OSError:
        pass
    return got


INFO = []  # #4773: info lines for --facts (no rule break)


def sort_record():
    try:
        with open(os.path.join(sd(), "pending-approval-sort.json"), encoding="utf-8") as f:
            r = json.load(f)
        return r if isinstance(r, dict) else {}
    except (OSError, ValueError):
        return {}


def user_only(c, rec, upd):
    """#4773: sorted bucket 2 or 4 and not edited since: waits silently (0069)."""
    r = rec.get(str(c.get("number")))
    return isinstance(r, dict) and r.get("bucket") in (2, 4) \
        and isinstance(r.get("sorted_at"), (int, float)) and upd <= r["sorted_at"]


def autosort(cards, rec):
    """#4773: run tools/sort-pending-approval when a Pending approval card
    has no record row or was edited after it (P0_AUTOSORT=0 turns it off).
    Read-only watch: --no-close, so it never drops a card."""
    if os.environ.get("P0_AUTOSORT") == "0":
        return rec
    for c in cards:
        if c.get("state") == "OPEN" and c.get("status") == "Pending approval":
            r = rec.get(str(c.get("number")))
            try:
                upd = datetime.fromisoformat(str(c.get("updated") or c.get("status_at")).replace("Z", "+00:00")).timestamp()
            except ValueError:
                continue
            if not isinstance(r, dict) or not isinstance(r.get("sorted_at"), (int, float)) or upd > r["sorted_at"]:
                tool = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools", "sort-pending-approval")
                try:
                    subprocess.run([sys.executable, "-I", tool, "--no-close"], capture_output=True, timeout=120, stdin=subprocess.DEVNULL)
                except (OSError, subprocess.SubprocessError):
                    pass
                return sort_record()
    return rec


def approval(now):
    del INFO[:]
    try:
        cards = fresh_cards(now) or []
        old, silent, rec = [], [], autosort(cards, sort_record())
        for c in cards:
            if c.get("state") == "OPEN" and c.get("status") == "Pending approval":
                since = c.get("status_at") or c.get("updated")  # the move, else any edit
                t = datetime.fromisoformat(str(since).replace("Z", "+00:00")).timestamp()
                upd = datetime.fromisoformat(str(c.get("updated") or since).replace("Z", "+00:00")).timestamp()
                if user_only(c, rec, upd):
                    silent.append(now - t)
                elif now - t > APPROVAL_MAX_H * 3600:
                    old.append(now - t)
        if silent:
            INFO.append("Pending approval: %d user-only, oldest %d h, waits silently (0069)"
                        % (len(silent), max(silent) // 3600))
        if old:
            return "approval queue: oldest card waits %d h" % (max(old) // 3600)
    except (OSError, ValueError, TypeError, AttributeError):
        pass
    return None


SIGNALS = (("fleet-busy", fleet), ("planner-gap", planner), ("approval-age", approval))


def card_cap_h():
    try:
        v = float(os.environ.get("P0_CARD_MAX_H") or CARD_MAX_H)
        return v if v > 0 else CARD_MAX_H
    except ValueError:
        return CARD_MAX_H


def cards():
    try:
        with open(cards_path(), encoding="utf-8") as f:
            return [c for c in json.load(f).get("items") or [] if isinstance(c, dict)]
    except (OSError, ValueError, TypeError, AttributeError):
        return []


def card_covers(c, now):
    """#4631: an open card (not Done/Verify) within the age cap."""
    try:
        if c.get("state") != "OPEN" or c.get("status") in ("Done", "Verify"):
            return False
        since = c.get("status_at") or c.get("updated")
        t = datetime.fromisoformat(str(since).replace("Z", "+00:00")).timestamp()
        return now - t <= card_cap_h() * 3600
    except (ValueError, TypeError, AttributeError):
        return False


def open_keys(signal, now):
    """[(key, age_min)] of delegate rows that cover SIGNAL and are open."""
    allr = rows(os.path.join(sd(), "delegate.jsonl"))
    done = {r.get("key") for r in allr if r.get("done")}
    cs = cards()
    out = []
    for r in allr:
        k = str(r.get("key") or "\0")
        if r.get("done") or k in done or ("p0-support:" + signal) not in str(r.get("text") or ""):
            continue
        named = [c for c in cs if k in str(c.get("title") or "")]
        if (named and not any(card_covers(c, now) for c in named)) \
                or not isinstance(r.get("t"), (int, float)):
            continue
        out.append((k, int((now - r["t"]) // 60)))
    return out


def state(now=None):
    """[(signal, why, [(key, age)])] for every signal over its threshold."""
    now = now or time.time()
    res = []
    for name, fn in SIGNALS:
        try:
            why = fn(now)
        except Exception:
            why = None
        if why:
            res.append((name, why, open_keys(name, now)))
    return res


def log_break(signal, why, now):
    """One rule break per signal per hour (manager-rules.log, read by check-office)."""
    try:
        m = os.path.join(sd(), "p0-support-break." + signal)
        if os.path.exists(m) and now - os.path.getmtime(m) < 3600:
            return
        with open(os.path.join(sd(), "manager-rules.log"), "a") as f:
            f.write(json.dumps({"time": int(now), "rule": "rule:p0-support",
                                "evidence": "none for %s: %s" % (signal, why)}, sort_keys=True) + "\n")
        open(m, "w").close()  # plain-write: empty mtime marker, no content
    except OSError:
        pass


def log_run(st, now):
    """#4571: one line per --facts run: time, fleet %, top cause, signals."""
    try:
        with open(os.path.join(sd(), "p0-support.log"), "a") as f:
            f.write("%s fleet=%s%% top=%s signals=%s\n" % (
                time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(now)),
                FLEET.get("pct", "?"), FLEET.get("top", "?"),
                ",".join(n for n, _, _ in st) or "none"))
    except OSError:
        pass


def main(mode):
    now = time.time()
    st = state(now)
    if mode == "--facts":
        log_run(st, now)
    if mode == "--key":
        ks = [k for _, _, kk in st for k, _ in kk[:1]]
        if any(not kk for _, _, kk in st):
            ks.append("none")
        print(" ".join(dict.fromkeys(ks)))
        return
    if mode == "--facts":
        for ln in INFO:
            print("- " + ln)
    for name, why, kk in st:
        if kk:
            if mode == "--facts":
                print("- P0 support: %s for %s (%s; open %dm)" % (kk[0][0], name, why, kk[0][1]))
            continue
        if mode == "--facts":
            print("- P0 support: none for %s (%s)" % (name, why))
            print('  Rule break: delegate it now: tools/delegate "p0-support:%s ..."' % name)
        else:
            print("none for %s (%s)" % (name, why))
            log_break(name, why, now)


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) > 1 else "--facts")
    except Exception:
        pass
    sys.exit(0)
