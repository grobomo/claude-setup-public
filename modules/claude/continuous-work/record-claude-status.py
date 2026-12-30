#!/usr/bin/env python3
"""record-claude-status.py - Claude Code PreToolUse hook (all tools).

Saves what Claude is doing right now, for the status line in the
todo app (#132, wiki/plans/claude-status-line.md). No model call:
a Bash call's own `description` is already a plain status line.

Writes STATE_DIR/status/NAME.json: {"name", "time", "text"}.
NAME = $CLAUDE_STATUS_NAME or the login name. Keeps only short text
(80 chars) and file BASE names: never commands or full paths.

Effort (#2796): STATE_DIR/status/NAME.effort {"time","level"} is
written by tools/route-start (workers) and show-claude-statusline.py
(manager), not by this hook; the app shows the level after the name.

Task line (#132): `record-claude-status.py --task "#N phrase"`
(tools/doing) writes STATE_DIR/status/NAME.task: {"time","task"}, a
manager-level line ("#138 Investigating SSH refusal") set by Claude
once per task. The app shows it above the hook's step line.
`--task ""` clears it.
Hand-off (#132, tools/secretary): `--hand "#N reading your comment"`
saves the current task in NAME.resume and shows the hand-off;
`--resume` restores it and prints it. A manual `--task` drops the
saved one (my own choice wins). `--current` prints the task line.

Now (#219): `--now` prints "N NAME" for every issue number that
starts a fresh task line, in STATE_DIR/status and each dir in
$CLAUDE_STATUS_DIRS (":"-separated). Fresh = NAME.json (the step
line) at most FRESH_S (900) s old, the status line's own rule. A name
in several dirs is ONE Claude (#448): newest step, newest task, as in
the app's status line, else a task and a step in different dirs
never met and the card missed Now. The
one rule for the board's Now column and the app's Now group.

Input: hook JSON on stdin. Always exits 0 and prints nothing
(never blocks or slows work). Source:
https://code.claude.com/docs/en/hooks (PreToolUse input).
History (#3896): every step line and every task change (a
"*** TASK: ... ***" line) is also appended to
STATE_DIR/status-log/NAME.log, see status_log.py.
Env (tests): STATE_DIR, CLAUDE_STATUS_NAME.
"""
import getpass
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
try:
    import status_log  # noqa: E402  #3896 history in status-log/NAME.log
except ImportError:  # #4135: a clone without status_log.py lost ALL status
    class status_log:  # noqa: N801  history is optional, status is not
        @staticmethod
        def write(*_a, **_k):
            return False

        @staticmethod
        def task_marker(text):
            return "*** TASK: %s ***" % text if text else "*** TASK CLEARED ***"

ISSUE_REF = re.compile(r"\(?#\d+\)?")
VERBS = {"Edit": "Editing", "Write": "Writing", "Read": "Reading",
         "NotebookEdit": "Editing"}


def clean(text):
    """One line, at most 80 chars, no "#N" (#166: the task line names
    the issue; a number here looked like another card being worked)."""
    return " ".join(ISSUE_REF.sub(" ", str(text or "")).split())[:80]


def status_text(tool, inp):
    """One short line for this tool call, or None to keep the old one."""
    if tool == "Bash":
        # no description: generic line, so an old one never lingers
        return clean(inp.get("description")) or "Running a command"
    if tool in VERBS:
        name = os.path.basename(str(inp.get("file_path") or ""))
        return f"{VERBS[tool]} {name}" if name else None
    if tool == "Agent":
        return "Helper: " + str(inp.get("description") or "task")
    if tool in ("WebSearch", "WebFetch"):
        return "Searching the web"
    return None  # small tools (ToolSearch...) keep the last line


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def log_line(text):
    """#3896: append to this agent's status log; never fails."""
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    status_log.write(state_dir(), name, text)


def status_path(ext):
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    d = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"), "status")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return name, os.path.join(d, name + ext)


def save(p, obj):
    tmp = p + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f)
    os.replace(tmp, p)


def set_task(text, by=""):
    """tools/doing: the task line; "" removes it. Returns exit code.
    #4001: by = who wrote it: "" (tools/doing, the manager's own
    words), "hand" (secretary hand-off), "secretary" (its title line),
    "timer" (write-task-line-from-transcript.py). Kept in the file."""
    text = " ".join(str(text).split())[:80]
    if text and not text.startswith("#"):
        print('task must start with the issue: "#N phrase"',
              file=sys.stderr)
        return 2
    if text != load_task():  # #3896: mark each task change
        log_line(status_log.task_marker(text))
    _, p = status_path(".task")
    if not text:
        if os.path.exists(p):
            # #1503: remember the card cleared, so the timer writer
            # does not put it straight back from the transcript.
            m = re.match(r"#(\d+)", load_task())
            if m:
                save(status_path(".cleared")[1],
                     {"card": m.group(1), "time": int(time.time())})
            os.remove(p)
        return 0
    save(p, {"time": int(time.time()), "task": text, **(
        {"by": by} if by else {})})
    return 0


def load_by():
    """#4001: who wrote the task line (see set_task); "" = tools/doing."""
    try:
        with open(status_path(".task")[1], encoding="utf-8") as f:
            return str(json.load(f).get("by") or "")
    except (OSError, ValueError, AttributeError):
        return ""


def is_hand(task):
    """#4001: task is a secretary hand-off line: marked by "hand", or
    an older one ending in HAND_TAIL."""
    return task.endswith(HAND_TAIL) or load_by() == "hand"


def load_task():
    try:
        with open(status_path(".task")[1], encoding="utf-8") as f:
            return json.load(f).get("task", "")
    except (OSError, ValueError, AttributeError):
        return ""


HAND_TAIL = "reading your comment"
# #712: the manager's standing duty card; shown when a saved line is
# too old to trust (a task left over from before a context reset).
DUTY_LINE = "#700 Reviewing worker PRs and replies"
STALE_S = 7200
MANAGER = "claude"  # status name of the manager (env MANAGER_NAME)


def age(p, now=None):
    """Seconds since the JSON file p was saved; None = no file."""
    try:
        with open(p, encoding="utf-8") as f:
            t = float(json.load(f).get("time"))
    except (OSError, ValueError, TypeError, AttributeError):
        return None
    return (time.time() if now is None else now) - t


def session_start():
    """#712 (SessionStart startup|clear): the manager's task line or
    saved resume line older than STALE_S is from an earlier session:
    drop the resume, show DUTY_LINE. Fresh lines stay. Other names
    (workers) are never touched."""
    name, t = status_path(".task")
    if name != (os.environ.get("MANAGER_NAME") or MANAGER):
        return 0
    r = status_path(".resume")[1]
    a = age(r)
    if a is not None and a > STALE_S:
        os.remove(r)
    a = age(t)
    if a is None or a > STALE_S:
        return set_task(DUTY_LINE)
    return 0


def hand(text):
    """secretary next (#132): show the hand-off ("#N reading your
    comment"), keeping the task it interrupts in NAME.resume.
    A second hand-off keeps the first saved task. No task: save ""
    so --resume clears the hand-off line (#405)."""
    _, r = status_path(".resume")
    cur = load_task()
    if is_hand(cur):  # a stuck hand-off is not a task
        cur = ""
    if not os.path.exists(r):
        save(r, {"time": int(time.time()), "task": cur})
    return set_task(text, "hand")


def resume():
    """secretary done (#132): put the interrupted task back; print it
    so the caller can focus its card. No saved task: print nothing."""
    _, r = status_path(".resume")
    try:
        with open(r, encoding="utf-8") as f:
            task = json.load(f).get("task", "")
    except (OSError, ValueError, AttributeError):
        return 0
    a = age(r)
    os.remove(r)
    if task and a is not None and a > STALE_S:  # #712: stale
        task = DUTY_LINE
    set_task(task or "")
    if task:
        print(task)
    return 0


FRESH_S = 900
# #395: only the FIRST #N counts: one Now card per Claude.
# Later numbers stay in the text (was every leading #N, #219).
LEAD_NUM = re.compile(r"^#(\d+)")


def ended_routes(base):
    """#778: {NAME: (card, time)} from STATE_DIR/ended/NAME.json, which
    `route-act release` writes when the router ends a route. Only the
    manager's own dir, so no write into a worker's files is needed."""
    out = {}
    d = os.path.join(os.path.dirname(base), "ended")
    try:
        names = os.listdir(d)
    except OSError:
        return out
    for n in names:
        if not n.endswith(".json"):
            continue
        try:
            with open(os.path.join(d, n), encoding="utf-8") as f:
                j = json.load(f)
            out[n[:-5][:20]] = (int(j["card"]), float(j["time"]))
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return out


def now_numbers(now=None):
    """#219: [(number, name)] from fresh task lines, all dirs."""
    base = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup"), "status")
    dirs = [base] + [d for d in os.environ.get(
        "CLAUDE_STATUS_DIRS", "").split(":") if d]
    now, out = now or time.time(), []
    step, task, order = {}, {}, []  # same merge as the app's status_blocks
    for d in dirs:
        try:
            names = sorted(n for n in os.listdir(d) if n.endswith(".json"))
        except OSError:
            continue
        for n in names:
            try:
                with open(os.path.join(d, n), encoding="utf-8") as f:
                    j = json.load(f)
                name, t = str(j["name"])[:20], float(j["time"])
            except (OSError, ValueError, KeyError, TypeError):
                continue
            if name not in step:
                order.append(name)
            step[name] = max(t, step.get(name, t))
            try:
                with open(os.path.join(d, n[:-5] + ".task"),
                          encoding="utf-8") as f:
                    k = json.load(f)
                kt, ktime = str(k["task"]).strip(), float(k.get("time", 0))
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                continue
            if kt and (name not in task or ktime > task[name][0]):
                task[name] = (ktime, kt)
    ended = ended_routes(base)
    for name in order:
        m = LEAD_NUM.match(task.get(name, (0, ""))[1])
        # #778: a line written before its route ended is dead
        e = ended.get(name)
        if m and e and e[0] == int(m.group(1)) and task[name][0] <= e[1]:
            continue
        if m and now - step[name] <= FRESH_S and (
                int(m.group(1)), name) not in out:
            out.append((int(m.group(1)), name))
    return out


def owner(n, now=None):
    """#626: the OTHER agent whose fresh task line leads with #n,
    else None. Me = this status name (not counted)."""
    me = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    me = me[:20]
    return next((who for k, who in now_numbers(now)
                 if k == int(n) and who != me), None)


def assigned_holder(n):
    """#4163: the worker (other than me) STATE_DIR/ASSIGN/WORKER assigns
    to card n, else None. An assigned card is that worker's alone (RCA
    0066). The retired PIN dir is read too until it is migrated (#3950)."""
    me = (os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser())[:20]
    for sub in ("ASSIGN", "PIN"):  # retired-ok: old dir until migrated
        d = os.path.join(state_dir(), sub)
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for w in names:
            try:
                with open(os.path.join(d, w), encoding="utf-8") as f:
                    card = f.read().strip()
            except OSError:
                continue
            if not w.startswith(".") and card == str(int(n)) and w != me:
                return w
    return None


def main():
    try:
        data = json.load(sys.stdin)
        text = status_text(data.get("tool_name") or "",
                           data.get("tool_input") or {})
    except (ValueError, AttributeError):
        return
    text = clean(text)
    if not text:
        return
    name, p = status_path(".json")
    save(p, {"name": name, "time": int(time.time()), "text": text})
    log_line(text)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--task"]:
        if len(sys.argv) != 3:
            print('usage: --task "#N phrase"', file=sys.stderr)
            sys.exit(2)
        # #4001: TASK_BY marks a writer other than tools/doing
        rc = set_task(sys.argv[2], os.environ.get("TASK_BY", ""))
        if rc == 0:  # my own choice wins over a saved hand-off resume
            r = status_path(".resume")[1]
            if os.path.exists(r):
                os.remove(r)
        sys.exit(rc)
    if sys.argv[1:2] == ["--assigned"] and len(sys.argv) == 3:
        print(assigned_holder(sys.argv[2]) or "")  # #4163
        sys.exit(0)
    if sys.argv[1:2] == ["--hand"] and len(sys.argv) == 3:
        sys.exit(hand(sys.argv[2]))
    if sys.argv[1:] == ["--now"]:
        for k, who in now_numbers():
            print(k, who)
        sys.exit(0)
    if sys.argv[1:2] == ["--owner"] and len(sys.argv) == 3:
        who = owner(sys.argv[2])  # #626: print the other holder
        print(who or "")
        sys.exit(0)
    if sys.argv[1:] == ["--session-start"]:
        sys.exit(session_start())
    if sys.argv[1:] == ["--resume"]:
        sys.exit(resume())
    if sys.argv[1:] == ["--is-hand"]:  # #4001: "1" when a hand-off shows
        print("1" if is_hand(load_task()) else "")
        sys.exit(0)
    if sys.argv[1:] == ["--current"]:  # #586: secretary next reads it
        print(load_task())
        sys.exit(0)
    try:
        main()
    except OSError:
        pass
    sys.exit(0)
