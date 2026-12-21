#!/usr/bin/python3 -I
"""Planner role agent: top up the backlog from plans (#999, phase 5 of #976).

Usage: refill-backlog-from-plans.py [--apply] [--starved]
  (no flag)  dry run: print the entries it would write
  --apply    write them to PLANNER_BACKLOG and stamp the run
  --starved  skip the cooldown (the router calls it when a worker is idle,
             decision 0099); STOP-ALL is still honoured, the stamp is written

Runs only when the backlog has fewer open entries than 2x the worker
count (open = not filed: wiki/plans/backlog.md plus PLANNER_BACKLOG,
minus the "backlog:<id>" keys tools/file-standing-card recorded).

Reads plans in wiki/plans/ whose first "Status:" word is planned,
building, reviewed or accepted, or "draft"/"proposed" when the Status paragraph
says a fresh subagent reviewed it (#1443); a Status saying "start only
if" is skipped (the plan waits on a condition). Plans that have a "## Phases" heading with a
numbered list ("1." "1b." "2." ...). A phase counts as built when its
item says built/done/merged followed by a #N, e.g. "(built: #996)",
or the Status paragraph says "phase N ... built" (not "not built"). For
each plan the FIRST unbuilt phase becomes one backlog entry (id
plan-STEM-N) starting "Plan:" and naming its source plan. Phases go in
order: if that entry exists already, or an open card names
"#PLAN phase N", the plan gives nothing this run.

No LLM: the rules above are exact, so a script is cheaper and has no
prompt-injection surface. It still uses the runner's caps (title 100,
body 4000, at most one entry per worker per run (decision 0099), @mentions and control chars
stripped) and the trigger's 30 min cooldown minus 5 min slack (stamp in
STATE_DIR/roles/planner/last-run), and skips while STOP-ALL exists.

PLANNER_BACKLOG lives in the state dir, never in the tracked repo
(#1003). tools/file-standing-card files its entries like backlog.md's.

Env (tests): PLANS_DIR, BACKLOG_LIST, PLANNER_BACKLOG, STANDING_STATE,
STATE_DIR, ROUTE_BOARD_CMD (default tools/board), PLANNER_WORKERS
(default: lines in ROUTE_ROSTER ~/.config/claude-setup/workers, else 1),
PLANNER_NOW (epoch). Exit 0 ok or skipped, 1 board list failed.
Plan: wiki/plans/auto-refill-queue.md
"""
import importlib.machinery, importlib.util, os, re, shlex, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))


def load(path, name):
    spec = importlib.util.spec_from_loader(
        name, importlib.machinery.SourceFileLoader(name, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


RUN = load(os.path.join(HERE, "run-role-agent.py"), "run_role_agent")
TRIG = load(os.path.join(HERE, "trigger-role-agent.py"), "trigger_role_agent")
FSC = load(os.path.join(ROOT, "tools", "file-standing-card"), "file_standing_card")

PLANS = os.environ.get("PLANS_DIR") or os.path.join(ROOT, "wiki", "plans")
STATE_DIR = RUN.STATE_DIR
ME = os.path.join(STATE_DIR, "roles", "planner")
ITEM = re.compile(r"^(\d+[a-z]?)\.\s+(.*)$")
BUILT = re.compile(r"(?i)\b(built|done|merged)\b[^\n]{0,60}?#\d+")


def env(k, d=None):
    return os.environ.get(k) or d


def workers():
    n = env("PLANNER_WORKERS")
    if n and n.isdigit():
        return int(n)
    p = env("ROUTE_ROSTER", os.path.expanduser("~/.config/claude-setup/workers"))
    try:
        with open(p) as f:
            c = sum(1 for x in f if len(x.split("#")[0].split()) == 3)
    except OSError:
        c = 0
    return c or 1


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def phases(text):
    """[(label, item text)] of the numbered list under "## Phases"."""
    m = re.search(r"(?ms)^## Phases[^\n]*\n(.*?)(?=^## |\Z)", text)
    out = []
    for line in (m.group(1) if m else "").splitlines():
        hit = ITEM.match(line)
        if hit:
            out.append([hit.group(1), hit.group(2)])
        elif out and line.strip():
            out[-1][1] += " " + line.strip()
    return [(a, " ".join(b.split())) for a, b in out]


def status_built(status, label):
    """Status line says "phase LABEL ... built" (not "not built")."""
    rx = (r"(?i)\bphases?\s+" + re.escape(label)
          + r"\b(?:(?!\bphase|\bnot\b)[^;.]){0,60}?\bbuilt\b")
    return re.search(rx, status) is not None


# First Status words (#1443). OPEN feed the backlog; the rest are known
# so tools/check-plan-phases can refuse a word nobody reads. "phase",
# "step", "part", "card" start progress notes ("phase 2 built (#N)").
OPEN = {"planned", "building", "reviewed", "accepted"}
KNOWN = OPEN | {"draft", "proposed", "parked", "decided", "done", "superseded",
                "dropped", "built", "waiting",
                "phase", "step", "part", "card"}
STATUS = re.compile(r"(?ms)^Status:\s*(.*?)(?=\n\s*\n|\n#|\Z)")


def status_word(status):
    m = re.match(r"[A-Za-z]+", status)
    return m.group(0).lower() if m else ""


def is_open(status):
    """(open?, skip reason) for a Status paragraph (one line)."""
    w = status_word(status)
    reviewed = re.search(r"(?i)fresh[- ]subagent", status) and \
        re.search(r"(?i)\breview", status)
    if w not in OPEN and not (w in ("draft", "proposed") and reviewed):
        return False, ""
    if re.search(r"(?i)\bstart only if\b", status):
        return False, "Status says 'start only if'"
    return True, ""


def candidate(path):
    """(id, key, entry text) for the first unbuilt phase, or None."""
    text = read(path)
    # The Status paragraph (it may wrap onto the next lines).
    st = STATUS.search(text)
    if not st:
        return None
    status = " ".join(st.group(1).split())
    ok, why = is_open(status)
    if not ok:
        if why:
            print(f"skip {os.path.basename(path)}: {why}")
        return None
    stem = os.path.basename(path)[:-3]
    h1 = re.search(r"(?m)^# (?:Plan:\s*)?(.+?)\s*$", text)
    name = h1.group(1) if h1 else stem
    card = re.search(r"\(#(\d+)\)", name)
    name = RUN.clean(re.sub(r"\s*\(#\d+\)", "", name), 60, False)
    for label, item in phases(text):
        if BUILT.search(item) or status_built(status, label):
            continue
        key = f"#{card.group(1)} phase {label}" if card else f"{stem} phase {label}"
        src = f"wiki/plans/{stem}.md"
        title = RUN.clean(f"{name} ({key})", RUN.MAX_TITLE, False)
        if key not in title:
            title = RUN.clean(f"Plan {stem} ({key})", RUN.MAX_TITLE, False)
        body = RUN.clean(
            f"Plan: Phase {label} of {src} ({key}). Build it as the plan "
            "says, with its tests, and mark the phase built in the plan "
            f'("built: #CARD"). Phase text: {item}', RUN.MAX_BODY, False)
        # A line starting "## " or "- filed:" would break the backlog file.
        entry = f"## plan-{stem}-{label}\n- title: {title}\n- source: {src}\n{body}\n"
        return f"plan-{stem}-{label}", key, entry
    return None


def ids(text):
    return {h.strip() for h in re.findall(r"(?m)^## (.+)$", text)}


def write_atomic(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


# The timer fires every 30 min and the stamp is written seconds after the
# tick, so a full 30 min cooldown skipped every other tick (#1077). Slack
# keeps the real cadence at the timer period. Must stay below the period.
COOLDOWN_SLACK = 300
COOLDOWN = TRIG.COOLDOWN - COOLDOWN_SLACK


KEEP_JOURNALS = 50


def journal(action, failed=False):
    """One journal file per applied run, for the /agents view (#1352);
    keeps the newest KEEP_JOURNALS. Never raises: a full disk must not
    fail the run."""
    try:
        entry = {"status": "failed" if failed else "ok", "last_action": action}
        if failed:
            entry["blockers"] = [action]
        RUN.write_journal(ME, entry)
        d = os.path.join(ME, "journal")
        ps = [os.path.join(d, n) for n in os.listdir(d) if n.endswith(".json")]
        ps.sort(key=lambda x: (os.path.getmtime(x), x), reverse=True)
        for old in ps[KEEP_JOURNALS:]:
            os.unlink(old)
    except OSError as e:
        print(f"journal not written: {e}", file=sys.stderr)


def builds_is_new():
    """#1942 (Phase 5 step 16, like #1923): pair "builds" is new or
    retired -> the new manager plans; this planner files no card. A
    missing, unreadable or unknown switch reads as old (today's
    behavior). Checked before any lock, stamp or journal."""
    try:
        sys.path.insert(0, os.path.join(ROOT, "modules", "cutover"))
        import cutover
        return cutover.is_new("builds", state=STATE_DIR)
    except Exception:
        return False


def main(argv):
    if builds_is_new():
        print("cut-over: builds is new, the planner does nothing")
        return 0
    note = []
    rc = run(argv, note)
    if "--apply" in argv and note:  # dry runs and STOP-ALL write nothing
        journal(note[0], failed=rc != 0)
    return rc


def run(argv, note):
    apply = "--apply" in argv
    starved = "--starved" in argv
    if os.path.exists(os.path.join(STATE_DIR, "STOP-ALL")):
        print("STOP-ALL set; skipping")
        return 0
    now = float(env("PLANNER_NOW", "0")) or time.time()
    stamp = os.path.join(ME, "last-run")
    try:
        last = float(read(stamp).strip())
    except ValueError:
        last = None
    if apply and not starved and last is not None and now - last < COOLDOWN:  # dry runs always look
        print(f"cooldown: last run {int((now - last) / 60)} min ago; skipping")
        note.append("cooldown")
        return 0
    mine = env("PLANNER_BACKLOG", FSC.PLANNER)
    tracked, own = read(env("BACKLOG_LIST", FSC.BACKLOG)), read(mine)
    filed = FSC.load_state()
    open_n = len(FSC.parse_backlog(tracked, filed)) + len(FSC.parse_backlog(own, filed))
    room = min(2 * workers() - open_n, workers())
    if room <= 0:
        print(f"backlog has {open_n} open entries (target {2 * workers()}); nothing to do")
        note.append("backlog full")
        return 0
    known = ids(tracked) | ids(own)
    cands = []
    for f in sorted(os.listdir(PLANS)) if os.path.isdir(PLANS) else []:
        c = candidate(os.path.join(PLANS, f)) if f.endswith(".md") else None
        if c and c[0] not in known:
            cands.append(c)
    new = []
    if cands:
        cmd = shlex.split(env("ROUTE_BOARD_CMD", os.path.join(ROOT, "tools", "board")))
        r = subprocess.run(cmd + ["list"], capture_output=True, text=True, timeout=120)
        if r.returncode:
            print(f"board list failed: {(r.stderr or r.stdout).strip()[:200]}")
            note.append("board list failed")
            return 1
        cards = r.stdout.lower()
        for cid, key, entry in cands:
            # "#976 phase 5" but not "#976 phase 50"
            if re.search(re.escape(key.lower()) + r"(?![0-9a-z])", cards):
                print(f"skip {cid}: open card names {key}")
                continue
            new.append((cid, entry))
            if len(new) >= room:
                break
    for cid, _ in new:
        print(("added " if apply else "would add ") + cid)
    if not new:
        print("no unbuilt plan phase to add")
    note.append(f"added {len(new)} cards" if new else "no unbuilt plan phase")
    if apply:
        if new:
            sep = "" if not own or own.endswith("\n") else "\n"
            head = "" if own else "# Planner backlog (#999; written by refill-backlog-from-plans.py)\n"
            write_atomic(mine, own + sep + head + "".join(e for _, e in new))
        write_atomic(stamp, f"{now:.0f}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
