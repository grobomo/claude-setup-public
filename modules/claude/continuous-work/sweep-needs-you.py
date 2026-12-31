#!/usr/bin/env python3
"""sweep-needs-you.py: flag the manager when "Needs you" asks pile up (#575).

"Needs you" = the app's two red groups, Needs approval and Needs
decision (serve-comms-app.py card_group, #127, #582). This script
imports the app and uses its own functions (open_asks, board,
card_group), so the rule is never copied.

Flags the manager (one row in worker-flags.jsonl, kind "needs-you",
shown by the manager's stop hook) when any of:
  - more than MAX_CARDS (3) cards need the user,
  - a card has been there more than MAX_WAIT_H (24) hours,
  - two or more cards ask for a gsu run (fold them into one
    approval-queue run, #559).
A card counts as a gsu ask by its ask only, never its title (#2227).
The approval-queue card (open ask with the queue-ask marker) is never a
gsu ask. A Pending approval card the open queue ask lists ("#N gsu:"),
or that approval-queue holds on a switch (#2216), counts 0 for
MAX_CARDS; the flag lists them on their own lines.
The flag lists every such card with its ask, so the manager answers
what decision 0069 lets it decide, or merges asks.
Dedupe: a flag is written only if it holds a card not flagged in the
last 24 h. The wait clock starts when the sweep first sees a card
(the board keeps no "since" time); a card that leaves restarts it.

Auto-queue (#1111): a "Waiting on user" card with no open ask (the
app's ask_kind over ALL its comments and its body) on 2 runs at least
AUTO_MIN_S apart goes back to Queued via `tools/board answered N`, so
the app never shows "Needs decision" with nothing to decide. Two runs
cover an ask the secretary outbox posts late. A card whose open prompt
is an ok|problem test prompt (ask_kind skips those, #551) goes to
Verify instead (`tools/board move N Verify`), so the test is kept.
Other columns (Pending approval) are never moved.

Pending approval (#1115): a card in "Pending approval" must have
something a script can check: (a) wiki/queue/N.steps on main (a gsu
step), (b) a workflow run waiting for approval that names #N (its head
commit or title, or the deploy queue entry wiki/queue/deploy-requests.json
for N), (c) an open ask of kind approval (a user action). None of
them on 2 runs AUTO_MIN_S apart: `tools/board answered N` (Queued) and
one secretary say. A read that fails moves nothing.

Merged PR, open test ask (#2710): the mover of #1906 was `tools/board
answered` (the secretary calls it on any user comment or reaction;
sync_now puts a card on Now): Verify -> Now/Queued after the PR merged.
A card in Queued with a merged PR (a closed PR titled "#N ...") and an
open ok|problem prompt goes back to Verify (`board move N Verify`) on
2 runs AUTO_MIN_S apart. A card in Now is only listed (the task-line
sync owns Now). `--list-strays` prints both, read-only.

Answer now (#1442): `--card N` runs the same check on one card at once
(no 2-sighting wait). tools/secretary relay calls it after it posts a
reply without an ask marker, so the card leaves "Needs decision" in
seconds. The 2-sighting rule stays for asks the outbox posts late.

Rate limit (#3959): a read GitHub refused for its rate limit (error
text has "rate limit", primary or secondary) is a skip, not a failure:
print one "SKIP sweep-needs-you: rate limited: ..." line, write no row,
move no card, exit 0. Any other read error (HTTP 502 ...) exits 1.

Usage: sweep-needs-you.py [--dry-run | --list-strays | --card N]  (dry run: print, write nothing)
Env: STATE_DIR, ROUTE_FLAGS (flag file, as tools/route-cards-to-
workers), COMMS_REPO and GH (as the app). Exit 0, or 1 when GitHub
or the board cannot be read (no flag then).
"""
import importlib.util
import json
import os
import re
import sqlite3
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
APP_SRC = os.path.join(HERE, "..", "..", "comms-app", "serve-comms-app.py")
MAX_CARDS = 3
MAX_WAIT_H = 24
DAY = 86400
ASK_MAX = 100  # chars of each ask in the flag
AUTO_MIN_S = 900  # 15 min between the two "no ask" sightings (#1111)
WAITING = "Waiting on user"
PENDING = "Pending approval"
SECRETARY = os.path.join(HERE, "..", "..", "..", "tools", "secretary")
NO_PENDING_SAY = ("No pending approval found (no steps, no waiting run, "
                  "no open ask); back to Queued")
BOARD = os.path.join(HERE, "..", "..", "..", "tools", "board")
RATE_LIMIT = re.compile(r"rate limit", re.I)
GSU = re.compile(r"\bgsu\b", re.I)
QUEUE_MARK = "<!-- queue-ask:"  # as tools/approval-queue QMARK
QUEUE_LINE = re.compile(r"^#(\d+) gsu:", re.M)
HELD_LINE = re.compile(r"^#(\d+) held:", re.M)
APPROVAL_QUEUE = os.path.join(HERE, "..", "..", "..", "tools", "approval-queue")
# #3264: max age of STATE/reception-board.txt before the sweep stops
# moving cards. None = 2 * app.BOARD_MAX_AGE.
COLUMNS_MAX_AGE_S = None


def load_app():
    sp = importlib.util.spec_from_file_location("comms_app", APP_SRC)
    app = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(app)
    return app


def ask_text(app, bodies):
    """The open ask in one line: the first text line of Claude's newest
    message (bodies newest first; the one ask_rules reads) and the
    marker's options, e.g. "Merge the two? [yes | no]". "" if none."""
    b = next((b for b in bodies if app.is_claude(b or "")), "")
    m = app.ASK.search(b)
    if not m:
        return ""
    rest = app.ASK.sub("", b).strip()
    rest = re.sub(r"^\[[^\]]*\]\s*", "", rest)  # the speaker tag
    line = next((l.strip() for l in rest.splitlines() if l.strip()), "")
    opts = " ".join(m.group(1).split())
    return (line[:ASK_MAX] + f" [{opts[:40]}]").strip()


def held_by_switch():
    """Set of card numbers approval-queue holds on a switch (#2216): its
    `count` prints "#N held: ..." on stderr. A failed run is the empty
    set (the sweep then counts them, as before)."""
    import subprocess
    try:
        p = subprocess.run([APPROVAL_QUEUE, "count"], capture_output=True,
                           text=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        return set()
    return {int(n) for n in HELD_LINE.findall(p.stderr or "")}


def open_issues(app):
    """Every open issue (and PR), 100 a page, at most 20 pages. Page 1
    alone missed old cards (#1111 review: 500+ open, page 1 ended at
    #1013). Same loop as the app's issue_comments."""
    out, page = [], 1
    while True:
        got = app.gh(f"repos/{app.REPO}/issues?state=open"
                     f"&per_page=100&page={page}") or []
        out += got
        if len(got) < 100 or page >= 20:
            return out
        page += 1


def needs_you(app):
    """[{n, title, grp, ask}] of open cards in Needs approval or Needs
    decision, by the app's own rule (as issue_list builds "grp")."""
    recent = app.newest_comments()
    issues = open_issues(app)
    asks = app.open_asks(recent, issues)
    st = app.board(full=True)
    out = []
    for i in issues:
        if "pull_request" in i:
            continue
        n = i["number"]
        s = app.norm_status(st.get(n, ""))
        grp = app.card_group(s, asks.get(n, (False, 0))[0])
        if not grp:
            continue
        # whole thread, not the 100-comment window: an older ask still shows
        bodies = thread_bodies(app, i)
        text = ask_text(app, bodies)
        raw = next((b for b in bodies if app.is_claude(b or "")), "")
        out.append({"n": n, "title": i.get("title", ""), "grp": grp,
                    "ask": text or f"{i.get('title', '')[:60]} (column {s}, no ask marker)",
                    "queue": QUEUE_MARK in raw and bool(app.ASK.search(raw)),
                    "listed": {int(x) for x in QUEUE_LINE.findall(raw)}
                    if QUEUE_MARK in raw else set()})
    mark_folded(out, app.NEEDS_APPROVAL)
    return out


def mark_folded(cards, approval):
    """Set c["via"] on each card (#2227): "queue" when the open queue ask
    lists it, "held" when approval-queue holds it, else "". The queue
    ask card itself and cards outside the approval group stay ""."""
    listed = set().union(*[c["listed"] for c in cards if c["queue"]])
    pend = [c for c in cards if c["grp"] == approval and not c["queue"]]
    hold = held_by_switch() if any(c["n"] not in listed for c in pend) else set()
    for c in cards:
        mine = c in pend
        c["via"] = ("queue" if mine and c["n"] in listed
                    else "held" if mine and c["n"] in hold else "")


def open_reminders(app):
    """Set of card numbers with an open secretary reminder for the board
    repo (#3916): an items row of kind reminder, status waiting, repo
    app.REPO. The DB is SECRETARY_DB (default as tools/secretary), read
    only. A missing DB means none. Any other read error raises
    RuntimeError: then nothing is moved."""
    db = os.environ.get("SECRETARY_DB") or os.path.expanduser(
        "~/.local/state/claude-setup/secretary.db")
    if not os.path.exists(db):
        return set()
    try:
        c = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=2)
        try:
            rows = c.execute("SELECT issue FROM items WHERE kind='reminder'"
                             " AND status='waiting' AND repo=?",
                             (app.REPO,)).fetchall()
        finally:
            c.close()
    except sqlite3.Error as e:
        raise RuntimeError(f"secretary DB: {e}")
    return {int(r[0]) for r in rows if r[0] is not None}


def waiting_no_ask(app, issues, st):
    """{N: "Queued" or "Verify"} for open cards in "Waiting on user"
    with no open ask: Verify when an ok|problem test prompt is open.
    Reads every comment (app.issue_comments), not the 100-comment
    window: there an old answered ask would look open, or a closed
    one unseen. The body counts as Claude's oldest message on a
    by-claude card, as in open_asks."""
    out = {}
    held = None
    for i in issues:
        n = i["number"]
        if "pull_request" in i or app.norm_status(st.get(n, "")) != WAITING:
            continue
        bs = thread_bodies(app, i)
        if app.ask_kind(bs):
            continue
        if held is None:  # #3916: read once, only if a card needs it
            held = open_reminders(app)
        if n in held:  # waiting for the reminder: stays in Waiting on user
            print(f"sweep-needs-you: #{n} stays Waiting (open reminder)")
            continue
        out[n] = "Verify" if test_prompt_open(app, bs) else "Queued"
    return out


def answer_now(app, n, move=None):
    """#1442: move card n at once if it is in "Waiting on user" with no
    open ask (no 2-sighting wait): the secretary calls this right after
    its reply is posted. Same rule and same move as the sweep
    (waiting_no_ask, board_move). Returns "Queued", "Verify" or ""
    (nothing moved). A read that fails moves nothing."""
    move = move or board_move
    try:
        if stale_columns(app, time.time()) is not None:  # #3264: no stale-copy moves
            return ""
        i = app.gh(f"repos/{app.REPO}/issues/{n}")
        if not isinstance(i, dict) or "number" not in i:
            return ""
        dest = waiting_no_ask(app, [i], app.board(full=True)).get(int(n), "")
    except (RuntimeError, OSError, ValueError, TypeError):
        return ""
    if dest and move(int(n), dest):
        print(f"sweep-needs-you: #{n} Waiting -> {dest} (answered, no open ask)")
        return dest
    return ""


def test_prompt_open(app, bs):
    """True if the open ask in bs is an ok|problem test prompt (#1088)."""
    p = app.ask_rules.rule_question(bs, False)
    return p is not None and app.ask_rules.is_test_prompt(p.buttons)


# #3146: {"N": {updated_at, read_at, bodies}} of comment bodies; main()
# loads and saves it (needs-you-thread-cache.json). A thread is re-read
# when the issue's updated_at changed (a new comment changes it) or its
# read_at (epoch s) is older than NEEDS_YOU_THREAD_MAX_AGE s (default
# 86400; no read_at = old), so saved state gets an age check (#3155,
# wiki/lessons/712). None = off. NOW: main()'s clock.
THREADS = None
NOW = None


def thread_max_age():
    """NEEDS_YOU_THREAD_MAX_AGE in s; missing, bad or < 0 -> 86400."""
    try:
        v = int(os.environ.get("NEEDS_YOU_THREAD_MAX_AGE", ""))
    except ValueError:
        return 86400
    return v if v >= 0 else 86400


def thread_bodies(app, i):
    """Every comment of issue dict i (newest first) plus its body, as
    open_asks reads a by-claude card."""
    k, upd = str(i["number"]), i.get("updated_at")
    hit = THREADS.get(k) if THREADS is not None and upd else None
    now = time.time() if NOW is None else NOW
    ra = hit.get("read_at") if hit else None
    fresh = isinstance(ra, (int, float)) and now - ra <= thread_max_age()
    if hit and hit.get("updated_at") == upd and fresh:
        bs = list(hit["bodies"])
    else:
        bs = [c.get("body") or "" for c in reversed(app.issue_comments(i["number"]))]
        if THREADS is not None and upd:
            THREADS[k] = {"updated_at": upd, "read_at": now, "bodies": bs}
    b = i.get("body") or ""
    if app.BY_CLAUDE in [lb.get("name") for lb in i.get("labels", [])]:
        b = b if app.is_claude(b) else "[claude] " + b
    return bs + [b]


def public_repo(app):
    """Repo holding wiki/queue and the workflow runs: PUBLIC_REPO (env,
    then board.env), else the app's repo."""
    r = os.environ.get("PUBLIC_REPO", "")
    p = os.environ.get("BOARD_CONFIG",
                       os.path.expanduser("~/.config/claude-setup/board.env"))
    try:
        for line in open(p, encoding="utf-8"):
            if not r and line.startswith("PUBLIC_REPO="):
                r = line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return r or app.REPO


def pending_evidence(app):
    """(steps, runs, deploys) read once per sweep. steps: set of N with
    wiki/queue/N.steps on main; runs: text of each run waiting for
    approval (title + head commit message); deploys: set of card numbers
    in the deploy queue. Raises RuntimeError/ValueError when GitHub
    cannot be read: then nothing is moved."""
    import base64
    repo = public_repo(app)
    files = app.gh(f"repos/{repo}/contents/wiki/queue?ref=main") or []
    steps = {int(m.group(1)) for f in files
             if (m := re.fullmatch(r"(\d+)\.steps", f.get("name", "")))}
    got = app.gh(f"repos/{repo}/actions/runs?status=waiting&per_page=100") or {}
    runs = [f"{r.get('display_title') or ''} "
            f"{(r.get('head_commit') or {}).get('message') or ''}"
            for r in got.get("workflow_runs", [])]
    f = app.gh(f"repos/{repo}/contents/wiki/queue/deploy-requests.json?ref=main")
    raw = base64.b64decode(f.get("content", "")) if isinstance(f, dict) else b"[]"
    deploys = {int(e["card"]) for e in json.loads(raw or b"[]")
               if isinstance(e, dict) and str(e.get("card", "")).isdigit()}
    return steps, runs, deploys


def pending_why(n, ask, ev):
    """"steps", "run" or "ask" (the first thing that makes #n really
    pending), "" if none. Pure."""
    steps, runs, deploys = ev
    if n in steps:
        return "steps"
    if any(re.search(rf"#{n}\b", t) for t in runs) or n in deploys:
        return "run"
    return "ask" if ask == "approval" else ""


def pending_no_item(app, issues, st, ev):
    """{N: destination} for open Pending approval cards with nothing
    pending. An open ask of any kind is never "nothing" (#1165): a
    decision ask goes to Waiting on user, only no ask goes to Queued."""
    out = {}
    for i in issues:
        n = i["number"]
        if "pull_request" in i or app.norm_status(st.get(n, "")) != PENDING:
            continue
        bs = thread_bodies(app, i)
        ask = app.ask_kind(bs)
        if not pending_why(n, ask, ev):
            # an open ok|problem test prompt keeps the test: Verify (#1088)
            out[n] = ("Waiting on user" if ask else
                      "Verify" if test_prompt_open(app, bs) else "Queued")
    return out


def merged_cards(app):
    """Set of card numbers with a merged PR in the public repo: a closed
    PR with merged_at whose title starts "#N". Raises on a read failure."""
    out = set()
    for page in range(1, 4):
        got = app.gh(f"repos/{public_repo(app)}/pulls?state=closed"
                     f"&per_page=100&page={page}") or []
        for p in got:
            m = re.match(r"#(\d+)\b", p.get("title") or "")
            if m and p.get("merged_at"):
                out.add(int(m.group(1)))
        if len(got) < 100:
            break
    return out


def merged_open_ask(app, issues, st, merged):
    """{N: column} for open cards in Queued or Now with a merged PR and
    an open ok|problem test prompt: they belong in Verify (#2710)."""
    out = {}
    for i in issues:
        n = i["number"]
        col = app.norm_status(st.get(n, ""))
        if "pull_request" in i or col not in ("Queued", "Now") or n not in merged:
            continue
        if test_prompt_open(app, thread_bodies(app, i)):
            out[n] = col
    return out


def auto_queue(stale, state, now, key="noask"):
    """(numbers to move, new state). state["noask"]: {"N": first time
    seen with no ask}. Move on a later run >= AUTO_MIN_S after the
    first sighting; a card that gets an ask or leaves is forgotten.
    Pure: the tests call it directly."""
    old = state.get(key, {})
    seen = {str(n): old.get(str(n), now) for n in stale}
    move = [n for n in stale if now - seen[str(n)] >= AUTO_MIN_S]
    for n in move:
        del seen[str(n)]
    return move, {**state, key: seen}


def stale_columns(app, now):
    """Age (s) of the app's columns copy when older than
    COLUMNS_MAX_AGE_S, else None; a missing file is stale (inf).
    #3264: an old copy showed #3252 in Queued while the board had it
    in Verify, so the sweep would move the wrong cards."""
    limit = COLUMNS_MAX_AGE_S or 2 * app.BOARD_MAX_AGE
    try:
        age = now - os.path.getmtime(os.path.join(app.STATE, "reception-board.txt"))
    except OSError:
        return float("inf")
    return age if age > limit else None


def board_move(n, dest):
    """Queued: `tools/board answered N`. Verify: `board move N Verify`
    (no say: the open test prompt is the message)."""
    import subprocess
    cmd = ["answered", str(n)] if dest == "Queued" else ["move", str(n), dest]
    r = subprocess.run([BOARD] + cmd, capture_output=True, text=True)
    return r.returncode == 0


def say_no_pending(ref):
    """One secretary say on ref (OWNER/NAME#N, the full form: a bare #N
    is refused, #766); False if it failed."""
    import subprocess
    r = subprocess.run([SECRETARY, "say", ref, NO_PENDING_SAY],
                       capture_output=True, text=True)
    return r.returncode == 0


def sweep(cards, state, now, approval="Needs approval"):
    """(flag row or None, new state). state: {"cards": {"N": {"first":
    t, "flagged": t or None}}}. Pure: the tests call it with a fake board."""
    old = state.get("cards", {})
    seen = {}
    for c in cards:
        k = str(c["n"])
        seen[k] = {"first": old.get(k, {}).get("first", now),
                   "flagged": old.get(k, {}).get("flagged")}
    why = []
    counted = [c for c in cards if not c.get("via")]
    if len(counted) > MAX_CARDS:
        why.append(f"{len(counted)} cards need the user (max {MAX_CARDS}): fold asks")
    late = [c for c in cards if now - seen[str(c["n"])]["first"] > MAX_WAIT_H * 3600]
    if late:
        why.append(f"{len(late)} waiting over {MAX_WAIT_H} h: answer or chase")
    gsu = [c for c in counted if c["grp"] == approval
           and not c.get("queue") and GSU.search(c["ask"])]
    if len(gsu) >= 2:
        why.append(f"{len(gsu)} cards ask for gsu ("
                   + " ".join(f"#{c['n']}" for c in gsu)
                   + "): make it one approval-queue run (#559)")
    fresh = [c for c in cards if seen[str(c["n"])]["flagged"] is None
             or now - seen[str(c["n"])]["flagged"] >= DAY]
    if not why or not fresh:
        return None, {"cards": seen}
    cards = sorted(cards, key=lambda c: seen[str(c["n"])]["first"])
    lines = [f"#{c['n']} {c['grp']}, {int((now - seen[str(c['n'])]['first']) // 3600)} h: "
             f"{c['ask']}" for c in cards if not c.get("via")]
    for via, label in (("queue", "in the approval queue"), ("held", "held by a switch")):
        ns = [c for c in cards if c.get("via") == via]
        if ns:
            lines.append(f"{label}: " + " ".join(f"#{c['n']}" for c in ns))
    for c in cards:
        seen[str(c["n"])]["flagged"] = now
    text = "Needs-you sweep: " + "; ".join(why)
    row = {"t": int(now), "card": cards[0]["n"], "worker": "needs-you-sweep",
           "pr": "", "kind": "needs-you", "text": text[:500],
           "full": text + "\nDecide what rule 0069 lets you, merge the rest:\n"
           + "\n".join(lines)}
    return row, {"cards": seen}


def state_dir():
    return os.environ.get("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup"))


def write_atomic(path, text):
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def save_flag(row):
    """Append one row to worker-flags.jsonl, keep the last 200 (the
    same file and cap as tools/route-cards-to-workers save_flag)."""
    p = os.environ.get("ROUTE_FLAGS", os.path.join(state_dir(), "worker-flags.jsonl"))
    try:
        with open(p, encoding="utf-8") as f:
            rows = f.read().splitlines()
    except OSError:
        rows = []
    write_atomic(p, "\n".join((rows + [json.dumps(row)])[-200:]) + "\n")


def main(argv, app=None, now=None, move=board_move, say=say_no_pending):
    if argv[:1] == ["--card"] and len(argv) == 2 and argv[1].isdigit():
        answer_now(app or load_app(), argv[1], move)  # #1442: one card, now
        return 0
    dry = "--dry-run" in argv or "--list-strays" in argv
    now = time.time() if now is None else now
    app = app or load_app()
    sp = os.path.join(state_dir(), "needs-you-sweep.json")
    try:
        with open(sp, encoding="utf-8") as f:
            state = json.load(f)
    except (OSError, ValueError):
        state = {}
    global THREADS, NOW
    NOW = now
    cp = os.path.join(state_dir(), "needs-you-thread-cache.json")
    try:
        with open(cp, encoding="utf-8") as f:
            THREADS = json.load(f)
        if not isinstance(THREADS, dict):
            THREADS = {}
    except (OSError, ValueError):
        THREADS = {}
    old = stale_columns(app, now)
    if old is not None:  # #3264: read and flag, but move nothing
        print(f"<4>sweep-needs-you: WARNING columns copy stale ({old:.0f} s);"
              " no column moves this run", file=sys.stderr)
        move = lambda n, dest: False  # noqa: E731
    try:
        issues = open_issues(app)
        stale = waiting_no_ask(app, issues, app.board(full=True))
        moves, state = auto_queue(list(stale), state, now)
        for n in stale:
            if dry and n not in moves:
                print(f"sweep-needs-you: #{n} Waiting, no open ask"
                      f" (-> {stale[n]} on the next run >= 15 min later)"
                      " [dry run]")
            elif n in moves and (dry or move(n, stale[n])):
                why = "open test prompt" if stale[n] == "Verify" else "no open ask"
                print(f"sweep-needs-you: #{n} Waiting -> {stale[n]} ({why})"
                      + (" [dry run]" if dry else ""))
        try:  # #1115: its own read; a failure moves nothing, keeps the state
            ev = pending_evidence(app)
            empty = pending_no_item(app, issues, app.board(full=True), ev)
            pmoves, state = auto_queue(list(empty), state, now, "nopend")
            for n, dest in empty.items():
                why = ("no steps, no waiting run, no open ask" if dest == "Queued"
                       else "open test prompt" if dest == "Verify"
                       else "open decision ask, no approval marker")
                if n not in pmoves:
                    print(f"sweep-needs-you: #{n} Pending approval, nothing pending"
                          " (moves on the next run >= 15 min later)"
                          + (" [dry run]" if dry else ""))
                elif dry:
                    print(f"sweep-needs-you: #{n} Pending approval -> {dest}"
                          f" ({why}) [dry run]")
                elif move(n, dest):
                    if dest == "Queued":
                        say(f"{app.REPO}#{n}")
                    print(f"sweep-needs-you: #{n} Pending approval -> {dest}"
                          f" ({why})")
        except (RuntimeError, OSError, ValueError, TypeError, AttributeError) as e:
            print(f"sweep-needs-you: pending approval not checked: {e}", file=sys.stderr)
        try:  # #2710: its own read; a failure moves nothing
            stray = merged_open_ask(app, issues, app.board(full=True),
                                    merged_cards(app))
            for n, col in stray.items():
                print(f"sweep-needs-you: #{n} in {col} has a merged PR and an"
                      " open test ask (belongs in Verify)")
            queued = [n for n, col in stray.items() if col == "Queued"]
            vmoves, state = auto_queue(queued, state, now, "stray")
            if "--list-strays" not in argv:
                for n in vmoves:
                    if not dry and move(n, "Verify"):
                        print(f"sweep-needs-you: #{n} Queued -> Verify"
                              " (merged PR, open test ask)")
        except (RuntimeError, OSError, ValueError, TypeError, AttributeError) as e:
            print(f"sweep-needs-you: strays not checked: {e}", file=sys.stderr)
        cards = needs_you(app)
    except (RuntimeError, OSError, ValueError) as e:
        if RATE_LIMIT.search(str(e)):  # #3959: a skip, not a failure
            print(f"SKIP sweep-needs-you: rate limited: {e}")
            return 0
        print(f"sweep-needs-you: cannot read the board: {e}", file=sys.stderr)
        return 1
    keep = {k: state[k] for k in ("noask", "nopend", "stray") if k in state}
    row, state = sweep(cards, state, now, app.NEEDS_APPROVAL)
    state.update(keep)
    print(f"sweep-needs-you: {len(cards)} card(s), "
          + ("flag: " + row["text"] if row else "no flag"))
    if dry:
        if row:
            print(row["full"])
        return 0
    if row:
        save_flag(row)
    os.makedirs(state_dir(), exist_ok=True)
    write_atomic(sp, json.dumps(state) + "\n")
    live = {str(i["number"]) for i in issues}  # closed issues drop out
    write_atomic(cp, json.dumps({k: v for k, v in THREADS.items()
                                 if k in live}) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
