#!/bin/sh
# check-status-now.sh [GRACE_S] (#522, part of #224): the board's Now
# column must match the Claudes' fresh task lines (the #166 bug: the
# status line and the board disagreed). Same rule as `board sync-now`
# (#219): now_numbers() from record-claude-status.py, same status dirs
# (CLAUDE_STATUS_DIRS, else that key in the board config).
# Fails, naming each mismatch, when:
#  - a fresh task line names #N and #N is not in Now (Verify and Done
#    are fine: sync-now leaves those, #380);
#  - a Now card has had no fresh task line for GRACE_S (default 1800)
#    seconds. The grace covers sync lag: Now is re-synced at most
#    every 15 min (wake-idle-claude.sh), and sync-now keeps a card 30
#    min after its line is gone (NOW_GRACE_MIN, #968), so a card can
#    lawfully sit in Now up to ~45 min; checks.conf passes 3600.
#  Exception (#1080): a Now card whose routes.db row says the worker
#  is done and the PR waits for review (state "review", or a PR set
#  and state not "running") is not missing a line: by design (#585)
#  it stays in Now until the PR merges. Counted in the ok line.
#  routes.db is opened read-only (ROUTE_DB, else the router's path);
#  missing, locked or odd -> no exception, no crash.
#  Grace (#763): a task line whose card was routed to a worker in the
#  last 10 min (routes.db "started") is not "not in Now": the board move
#  may not have landed yet. A Now card with an open PR whose title
#  starts "#N " or says "(part of #N)" is not missing a line either, for
#  manager cards too (no routes.db row needed); the PRs are read with
#  gh pr list (STATUS_NOW_PRS replaces that command in tests; failure
#  -> no exception).
#  Only a card in Queued is "not in Now" (#763): a card in Verify, Done,
#  Parked, Waiting on user, Pending approval, or gone from the board
#  (closed, archived: a finished run's last line) needs no move. So the
#  check reads the whole board (board list), not three columns.
#  The same PR rule covers a task line on a Queued card (a fix run on
#  a card with an open PR, #763), and a title may list cards "#1, #2 x".
#  A PR merged in the last hour also counts as the PR above (the card
#  waits for the move to Verify).
#  Split run (#763): a task line "#N Splitting the P0: ..." names a P0
#  card that is not in Now by design (tools/route-start); not a failure.
#  A Now card tagged {blocked} (board block adds the label but leaves
#  the card in Now, #410) is waiting by design: not "no task line".
# Board unreadable (error, timeout) -> ok, output says skipped.
# Test hooks: ROUTE_DB, STATUS_NOW_PRS, STATUS_NOW_BOARD (board command), STATUS_NOW_TIME
# (epoch s), STATE_DIR (status files), BOARD_CONFIG.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export ROOT="$here/../../../.."
export GRACE="${1:-1800}"
exec python3 -I -B -c '
import calendar, importlib.util, json, os, re, sqlite3, subprocess, sys, time
root, grace = os.environ["ROOT"], float(os.environ["GRACE"])
now = float(os.environ.get("STATUS_NOW_TIME") or time.time())
board = os.environ.get("STATUS_NOW_BOARD") or root + "/tools/board"
if "CLAUDE_STATUS_DIRS" not in os.environ:  # as tools/board now_numbers
    cfg = os.environ.get("BOARD_CONFIG") or os.path.expanduser(
        "~/.config/claude-setup/board.env")
    try:
        for line in open(cfg, encoding="utf-8"):
            k, _, v = line.strip().partition("=")
            if k.strip() == "CLAUDE_STATUS_DIRS":
                os.environ["CLAUDE_STATUS_DIRS"] = v.strip()
    except OSError:
        pass
spec = importlib.util.spec_from_file_location("rcs",
    root + "/modules/claude/continuous-work/record-claude-status.py")
rcs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rcs)
fresh = dict((str(n), who) for n, who in rcs.now_numbers(now))
recent = {str(n) for n, _ in rcs.now_numbers(now - grace)} | set(fresh)
try:
    p = subprocess.run([board, "list"],
                       capture_output=True, text=True, timeout=15,
                       stdin=subprocess.DEVNULL,
                       env=dict(os.environ, BOARD_STALE_OK="1"))  # #792
    if p.returncode:
        raise OSError((p.stderr or p.stdout).strip()[:80] or "exit %d" % p.returncode)
except (OSError, subprocess.SubprocessError) as e:
    print("skipped: cannot read the board (%s)" % e); sys.exit(0)
col, blocked = {}, set()
for line in p.stdout.splitlines():
    m = re.match(r"#(\d+) \[([^]]*)\]", line)  # "(copy N min old)" never matches
    if m: col[m.group(1)] = m.group(2)
    if m and "{blocked}" in line: blocked.add(m.group(1))
def cfg_get(key):
    if os.environ.get(key):
        return os.environ[key]
    cfg = os.environ.get("BOARD_CONFIG") or os.path.expanduser(
        "~/.config/claude-setup/board.env")
    try:
        for line in open(cfg, encoding="utf-8"):
            k, _, v = line.strip().partition("=")
            if k.strip() == key:
                return v.strip()
    except OSError:
        pass
    return ""
def open_pr_cards():  # #763: card numbers named by an open PR title
    try:
        cmd = os.environ.get("STATUS_NOW_PRS")
        if cmd:
            argvs = [[cmd]]
        else:
            repo = (cfg_get("PR_REPO") or cfg_get("PUBLIC_REPO")
                    or cfg_get("REPO"))
            if not repo:
                return set()
            gh = os.environ.get("STATUS_NOW_GH") or "gh"  # test hook
            # #3899: open PRs apart from recent merged ones, so an open
            # PR older than the newest 100 PRs still counts
            base = [gh, "pr", "list", "-R", repo, "--json",
                    "title,state,mergedAt"]
            argvs = [base + ["--state", "open", "--limit", "200"],
                     base + ["--state", "merged", "--limit", "50"]]
        texts = []
        for argv in argvs:
            p = subprocess.run(argv, capture_output=True, text=True,
                               timeout=15, stdin=subprocess.DEVNULL)
            if p.returncode:
                return set()
            texts.append(p.stdout)
        out = set()
        try:  # gh prints JSON; a test hook may print plain titles
            titles = []
            for j in [x for t in texts for x in json.loads(t)]:
                m = re.match(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$", j.get("mergedAt") or "")
                ts = (calendar.timegm(time.strptime(j["mergedAt"], "%Y-%m-%dT%H:%M:%SZ"))) if m else 0
                if j.get("state") == "OPEN" or (m and now - ts <= 3600):  # merge lag
                    titles.append(j.get("title", ""))
        except (ValueError, TypeError, AttributeError):
            titles = "".join(texts).splitlines()
        for t in titles:
            m = re.match(r"((?:#\d+(?!\d)(?:,? *(?:and )?)?)+)", t)  # "#1, #2 x"
            if m: out.update(re.findall(r"#(\d+)", m.group(1)))
            out.update(re.findall(r"\(part of #(\d+)\)", t))
        return out
    except (OSError, subprocess.SubprocessError):
        return set()
sys.path.insert(0, root + "/modules/cutover")
try:
    import cutover  # #1957: builds new = routes.db is stale, skip it
    def builds_new(): return cutover.is_new("builds")
except Exception:  # missing or broken switch reads as old
    def builds_new(): return False
def routed_recently():  # #763: cards routed in the last 10 min
    if builds_new():
        return set()
    p = os.environ.get("ROUTE_DB") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
        "claude-setup", "routes.db")
    try:
        if not os.path.exists(p):
            return set()
        c = sqlite3.connect("file:%s?mode=ro" % p, uri=True, timeout=2)
        try:
            rows = c.execute("SELECT card, started FROM routes").fetchall()
        finally:
            c.close()
        return {str(r[0]) for r in rows if r[1] and now - float(r[1]) <= 600}
    except (sqlite3.Error, OSError, ValueError, TypeError):
        return set()
def waiting_for_review():  # #1080: cards whose PR waits, per routes.db
    if builds_new():
        return set()
    p = os.environ.get("ROUTE_DB") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
        "claude-setup", "routes.db")
    try:
        if not os.path.exists(p):
            return set()
        c = sqlite3.connect("file:%s?mode=ro" % p, uri=True, timeout=2)
        try:
            rows = c.execute("SELECT card, state, pr FROM routes").fetchall()
        finally:
            c.close()
        return {str(r[0]) for r in rows if r[1] == "review"
                or (r[2] and r[1] != "running")}
    except (sqlite3.Error, OSError, ValueError):
        return set()
def splitting():  # #763: cards named by a split run task line
    out = set()
    dirs = [os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"), "status")] + [d for d in os.environ.get(
        "CLAUDE_STATUS_DIRS", "").split(":") if d]
    for d in dirs:
        try:
            names = [n for n in os.listdir(d) if n.endswith(".task")]
        except OSError:
            continue
        for n in names:
            try:
                with open(os.path.join(d, n), encoding="utf-8") as f:
                    m = re.match(r"#(\d+) Splitting the P0\b", str(json.load(f)["task"]))
            except (OSError, ValueError, KeyError, TypeError):
                continue
            if m: out.add(m.group(1))
    return out
split = splitting()
bad = []
new = set()
if any(col.get(n) == "Queued" for n in fresh):
    # #763: a worker fix run on a card back in Queued has an open PR
    new = routed_recently() | open_pr_cards()
for n, who in sorted(fresh.items(), key=lambda x: int(x[0])):
    if col.get(n) == "Queued" and n not in new and n not in split:
        bad.append("#%s (task line of %s) not in Now" % (n, who))
now_cards = sorted((n for n, s in col.items() if s == "Now"), key=int)
review = waiting_for_review() if any(n not in recent for n in now_cards) else set()
if any(n not in recent and n not in review and n not in blocked
       for n in now_cards):
    review = review | open_pr_cards()
waiting = 0
for n in now_cards:
    if n not in recent and n in blocked:
        waiting += 1
    elif n not in recent and n in review:
        waiting += 1
    elif n not in recent:
        bad.append("#%s in Now, no task line for %ds" % (n, grace))
if bad:
    print("status vs Now: " + "; ".join(bad)); sys.exit(1)
print("Now matches: %d cards, %d fresh task lines%s" % (len(now_cards), len(fresh),
      ", %d waiting for review" % waiting if waiting else ""))
'
