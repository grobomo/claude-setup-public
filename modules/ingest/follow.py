#!/usr/bin/env python3
"""follow.py: board catch-up pass and one-way board follower (#1803, Phase 5-3, part of #1728).
Run: python3 -I follow.py catchup --socket HUB --repo OWNER/REPO --since T0
     python3 -I follow.py follow  --socket HUB --repo OWNER/REPO --state-file FILE
     python3 -I follow.py import  --socket HUB --export FILE.json   (a main pass from an export)
Reads the board with `gh api` (read only, paged). A card changed after T0 is one whose
updated_at is newer than T0 (a label edit leaves created_at old, so created_at would miss it).
A pass imports new open cards and records changed fields of known cards as a journal entry
of type board.update (the hub has no task-update route; the newest entry wins). Catch-up
repeats until a pass finds nothing new; after MAX_PASSES it fails loudly (exit 2: the board
is churning). Plan: wiki/plans/rebuild-phase-5.md, section "Board import"."""
import argparse
import calendar
import json
import os
import signal
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_board import HOLD, HubError, call  # noqa: E402
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "cutover"))
import cutover  # noqa: E402

MAX_PASSES = 5
PAGE = 100
FIELDS = ("title", "column", "labels", "priority", "pr")
PRIO = ("P0", "P1", "P2", "P3")
PAIR = "builds"
READ_TIMEOUT_S = float(os.environ.get("FOLLOW_READ_TIMEOUT_S") or 45)  # per gh / cards-json read (#3477)
PASS_MAX_S = float(os.environ.get("FOLLOW_PASS_MAX_S") or 100)  # whole follow pass (#3500)
_deadline = None  # monotonic time the running follow pass must end by; None = no budget
_doing = None  # the read in progress, named for the SIGTERM line (#3694)
HUB_OWNED = ("column", "labels")  # the hub owns these once builds is new (#3028)


class Churn(Exception):
    pass


class RateLimited(HubError):
    """gh hit a GitHub rate limit: a skip for the follower, not a failure (#3835)."""


def rate_limited(r):
    """True when a finished gh run was refused by the GitHub rate limit: exit 75 (EX_TEMPFAIL)
    or 'rate limit exceeded' in stderr."""
    return r.returncode == 75 or "rate limit exceeded" in r.stderr.lower()


def read_timeout(what):
    """Timeout for one read: READ_TIMEOUT_S, cut to the time left in the pass budget (#3500).
    Returns (seconds, budget_is_limit). An used-up budget raises HubError naming it."""
    if _deadline is None:
        return READ_TIMEOUT_S, False
    left = _deadline - time.monotonic()
    if left <= 0:
        raise HubError("follow pass budget FOLLOW_PASS_MAX_S=%g s used up before %s" % (PASS_MAX_S, what))
    return (left, True) if left < READ_TIMEOUT_S else (READ_TIMEOUT_S, False)


def on_term(signum, frame):
    """SIGTERM (a runtime-limit kill): say which read was in progress, then exit 143 (#3694).
    SystemExit unwinds subprocess.run, which kills its child; the state file is only
    written at the end of a pass, so it stays as it was."""
    print("follow: killed by TERM in %s" % (_doing or "no read"), file=sys.stderr, flush=True)
    sys.exit(128 + signal.SIGTERM)


def ts(iso):
    """ISO 8601 UTC ('2026-12-21T10:00:00Z') -> epoch seconds."""
    return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))


def card_of(issue):
    """One REST issue -> the fields the hub keeps. column and pr come from the project item
    when the reader adds them (tools/board); a plain REST issue has neither (None)."""
    labels = sorted(x["name"] if isinstance(x, dict) else x for x in issue.get("labels", []))
    prio = next((x for x in labels if x in PRIO), None)
    return {"number": issue["number"], "title": issue["title"], "state": issue.get("state", "open"),
            "column": issue.get("column"), "labels": labels, "priority": prio,
            "pr": issue.get("pr"), "updated_at": issue["updated_at"],
            "created_at": issue.get("created_at", issue["updated_at"])}


def columns(board_cmd):
    """card number -> column (Status), from `board cards-json` (one read; the REST issue has no column)."""
    global _doing
    t, _ = read_timeout("board cards-json")
    _doing = "board cards-json"
    r = subprocess.run(board_cmd.split() + ["cards-json"], capture_output=True, text=True, timeout=t)
    if r.returncode != 0:
        raise HubError("board cards-json: %s" % r.stderr.strip()[:200])
    return {c["number"]: c.get("status") for c in json.loads(r.stdout or "[]")}


def read_board(repo, since=None, board_cmd="board"):
    """All issues (open only, or every state changed since T0), every page, each with its real
    column from `board cards-json`. A card the board has no column for keeps None (#2687)."""
    q = "state=open" if since is None else "state=all&since=%s" % since
    global _doing
    out, page = [], 1
    while True:
        t, by_budget = read_timeout("gh api page %d" % page)
        _doing = "gh api page %d" % page
        try:
            r = subprocess.run(["gh", "api", "repos/%s/issues?%s&per_page=%d&page=%d" % (repo, q, PAGE, page)],
                               capture_output=True, text=True, timeout=t)
        except subprocess.TimeoutExpired:
            if by_budget:
                raise HubError("follow pass budget FOLLOW_PASS_MAX_S=%g s used up in gh api page %d" % (PASS_MAX_S, page))
            raise HubError("gh api page %d: timed out after %gs" % (page, READ_TIMEOUT_S))
        if r.returncode != 0:
            if rate_limited(r):
                raise RateLimited("gh api page %d: %s" % (page, r.stderr.strip()[-200:]))
            raise HubError("gh api page %d: %s" % (page, r.stderr.strip()[:200]))
        items = json.loads(r.stdout or "[]")
        out += [card_of(i) for i in items if "pull_request" not in i]
        if len(items) < PAGE:
            break
        page += 1
    try:
        cols = columns(board_cmd)
    except subprocess.TimeoutExpired:
        if _deadline is not None and _deadline - time.monotonic() <= 0:
            raise HubError("follow pass budget FOLLOW_PASS_MAX_S=%g s used up in board cards-json" % PASS_MAX_S)
        # a slow column read must not lose the pass: title, labels and the rest still apply;
        # the column is left alone and the follower keeps its watermark so the next pass retries
        print("follow.py: board cards-json timed out after %gs: column read skipped this pass" % READ_TIMEOUT_S)
        for c in out:
            c["column"], c["column_unread"] = None, True
        return out
    for c in out:
        c["column"] = cols.get(c["number"])
    return out


def changed_since(cards, since):
    """Cards made or changed after T0. Keyed on updated_at (#1803 mutation: created_at fails)."""
    t0 = ts(since)
    return [c for c in cards if ts(c["updated_at"]) > t0]


def overlay(task, entries):
    """One task + its journal entries -> the fields the hub keeps now: the payload,
    then each board.update body on top (the newest entry wins). Pure."""
    p = task.get("payload") or {}
    v = {k: p.get(k) for k in FIELDS}
    v["title"] = task["title"]
    v.update(task=task["id"], closed=False, updated_at=p.get("updated_at"))
    for e in entries or ():
        if e.get("type") == "board.update":
            v.update(e.get("body") or {})
    return v


def hub_call(sock, method, path, body=None):
    """One hub request. Inside a follow pass a used-up budget ends it before the call (#3583)."""
    if _deadline is not None and _deadline - time.monotonic() <= 0:
        raise HubError("follow pass budget FOLLOW_PASS_MAX_S=%g s used up before %s %s" % (PASS_MAX_S, method, path))
    global _doing
    _doing = "hub %s %s" % (method, path)
    return call(sock, method, path, body)


def hub_view(sock, only=None):
    """board card number -> {fields..., task, closed}: payload overlaid by board.update entries.
    only: a set of card numbers; the journal is read for those tasks alone (one GET /tasks, then at
    most len(only) GET /journal) and the other cards are left out of the view (#3583)."""
    out = {}
    for t in hub_call(sock, "GET", "/tasks")["tasks"]:
        n = (t.get("payload") or {}).get("board_card")
        if n is None or (only is not None and n not in only):
            continue
        out[n] = overlay(t, hub_call(sock, "GET", "/journal?task=%s" % t["id"])["entries"])
    return out


def apply(sock, cards, view=None, is_new=None):
    """Import or update cards. Returns the numbers that changed the hub (new or updated).
    Once pair `builds` is new (read as modules/sync/shim.py reads it, cutover.is_new) the
    hub is the source of column and labels: a known card's changes to them are skipped, so
    the shim's own board moves are never re-imported (#3028, plan rebuild-phase-5 Pair 3).
    A new card is still imported whole, with hold "imported" unless builds is new (#3336).
    Read once per pass."""
    view = hub_view(sock, {c["number"] for c in cards}) if view is None else view
    hub_owns = cutover.is_new(PAIR) if is_new is None else is_new
    done = []
    for c in cards:
        v = view.get(c["number"])
        closed = c["state"] != "open"
        if v is None:
            if closed:
                continue  # closed cards carry no work and are not imported (plan)
            p = {"board_card": c["number"], "updated_at": c["updated_at"]}
            p.update({k: c[k] for k in FIELDS if k != "title"})
            t = {"title": c["title"], "payload": p}
            if not hub_owns:
                t["hold"] = HOLD  # builds old/shadow: the shim must not act on it yet (#3336)
            hub_call(sock, "POST", "/tasks", t)
            done.append(c["number"])
            continue
        body = {k: c[k] for k in FIELDS if v.get(k) != c[k] and not (hub_owns and k in HUB_OWNED)
                and not (k == "column" and c.get("column_unread"))}
        if closed != v["closed"]:
            body["closed"] = closed
        if body:
            body["updated_at"] = c["updated_at"]
            hub_call(sock, "POST", "/journal", {"task": v["task"], "type": "board.update", "body": body})
            done.append(c["number"])
    return done


def catchup(sock, repo, since, reader=read_board, passes=MAX_PASSES, log=print):
    """Repeat passes over cards changed since T0 until one changes nothing; Churn after `passes`."""
    for n in range(1, passes + 1):
        got = apply(sock, changed_since(reader(repo, since), since))
        log("catchup pass %d: %d changed%s" % (n, len(got), "".join(" #%s" % x for x in got)))
        if not got:
            return n
    raise Churn("board churning: still changing after %d catch-up passes" % passes)


def follow(sock, repo, state_file, reader=read_board, board_cmd="board"):
    """One follower tick: catch up from the newest updated_at seen last tick. The whole pass ends
    by PASS_MAX_S (a HubError naming the budget, state file unchanged), so a slow gh cannot hang it (#3500)."""
    global _deadline
    _deadline = time.monotonic() + PASS_MAX_S
    try:
        _follow(sock, repo, state_file, reader, board_cmd)
    finally:
        _deadline = None


def _follow(sock, repo, state_file, reader, board_cmd):
    try:
        since = open(state_file).read().strip()
    except OSError:
        raise HubError("no state file %s: write the import T0 into it first" % state_file)
    cards = reader(repo, since, board_cmd=board_cmd) if reader is read_board else reader(repo, since)
    catchup(sock, repo, since, reader=lambda r, s: cards)
    if any(c.get("column_unread") for c in cards):
        return  # keep the watermark: the next tick re-reads these cards with their columns
    newest = max([since] + [c["updated_at"] for c in cards], key=ts)
    with open(state_file + ".tmp", "w") as f:
        f.write(newest + "\n")
    os.replace(state_file + ".tmp", state_file)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("mode", choices=("catchup", "follow", "import"))
    ap.add_argument("--socket", required=True)
    ap.add_argument("--repo")
    ap.add_argument("--since", help="T0, ISO UTC, e.g. 2026-12-21T10:00:00Z")
    ap.add_argument("--state-file")
    ap.add_argument("--board-cmd", default="board", help="command that answers `cards-json`")
    ap.add_argument("--export", help="import mode: a JSON file {cards: [issue...]}")
    a = ap.parse_args(argv)
    if a.mode == "follow":
        signal.signal(signal.SIGTERM, on_term)
    try:
        if a.mode == "import":
            with open(a.export) as f:
                got = apply(a.socket, [card_of(i) for i in json.load(f)["cards"]])
            print("import: %d changed" % len(got))
        elif a.mode == "catchup":
            catchup(a.socket, a.repo, a.since, reader=lambda r, s: read_board(r, s, a.board_cmd))
        else:
            follow(a.socket, a.repo, a.state_file, board_cmd=a.board_cmd)
    except RateLimited as e:
        if a.mode != "follow":
            print("FAIL follow.py: %s" % e, file=sys.stderr)
            return 1
        print("SKIP follow.py: rate limited, state file kept, next tick retries (%s)" % str(e).splitlines()[-1][:100])
        return 0
    except Churn as e:
        print("FAIL follow.py: %s" % e, file=sys.stderr)
        return 2
    except (HubError, OSError, KeyError, ValueError, TypeError) as e:
        print("FAIL follow.py: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
