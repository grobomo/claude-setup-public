#!/usr/bin/env python3
"""PreCompact hook (#4745, dl-dad06338): save a short state note and set
the restart-wanted mark, so the next stop can hand off and restart.
Hook input (stdin JSON) has trigger (manual|auto), session_id,
transcript_path. Docs: https://code.claude.com/docs/en/hooks (PreCompact).
Writes STATE_DIR/precompact-state.md and STATE_DIR/restart-wanted.
Never blocks the compaction: always exit 0, no output.
"""
import getpass, json, os, re, sys, time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "runner"))
from handoff_schema import format_handoff, handoff_problems

NOISE = ("Stop hook feedback:", "KEEP WORKING.", "SESSION FACTS (", "<task-notification>",
         "[SYSTEM NOTIFICATION", "<command-", "<local-command", "Caveat:")
PATH_RE = re.compile(r"(?:~|\.{0,2})/[\w.~/+-]+")


def transcript_fields(path, max_rows=400):
    """Fields a transcript can give (#4832): open ask (newest real user
    text, verbatim, with time), last finding (newest Claude text line plus
    the newest file path touched), next command (newest Bash command)."""
    ask = finding = cmd = fpath = ""
    try:
        with open(path, "rb") as f:
            f.seek(max(0, os.path.getsize(path) - 2_000_000))
            rows = f.read().decode("utf-8", "replace").splitlines()[-max_rows:]
    except (OSError, TypeError):
        return {}
    for line in rows:
        try:
            d = json.loads(line)
            m = d.get("message") or {}
            c = m.get("content")
        except (ValueError, AttributeError):
            continue
        if isinstance(c, str):
            c = [{"type": "text", "text": c}]
        for b in c if isinstance(c, list) else []:
            if not isinstance(b, dict):
                continue
            if b.get("type") == "text" and d.get("type") == "user":
                t = re.sub(r"<system-reminder>.*?</system-reminder>", "", b.get("text", ""), flags=re.S).strip()
                if t and not t.startswith(NOISE):
                    ask = "(%s) %s" % (str(d.get("timestamp", ""))[:19], t[:1500])
            elif b.get("type") == "text" and d.get("type") == "assistant":
                t = " ".join(b.get("text", "").split())
                if t:
                    finding = t[:400]
            elif b.get("type") == "tool_use":
                i = b.get("input") or {}
                if b.get("name") == "Bash" and i.get("command"):
                    cmd = str(i["command"])[:400]
                if i.get("file_path"):
                    fpath = str(i["file_path"])
    if finding and fpath and fpath not in finding:
        finding += " [file: %s]" % fpath
    elif finding and not PATH_RE.search(finding):
        finding = ""  # no kept path: refused, not guessed
    return {"open ask": ask, "last finding": finding, "next command": cmd}


def task_now(st):
    name = os.environ.get("CLAUDE_STATUS_NAME") or getpass.getuser()
    try:
        with open(os.path.join(st, "status", name + ".task"), encoding="utf-8") as f:
            return str(json.load(f).get("task") or "").strip()
    except (OSError, ValueError, AttributeError):
        return ""


def newest_transcript():
    """Newest *.jsonl under ~/.claude/projects (restart path, no hook input)."""
    best, bt = "", -1
    root = os.path.expanduser("~/.claude/projects")
    for dp, _, fs in os.walk(root):
        for n in fs:
            fp = os.path.join(dp, n)
            try:
                if n.endswith(".jsonl") and os.path.getmtime(fp) > bt:
                    best, bt = fp, os.path.getmtime(fp)
            except OSError:
                pass
    return best


def write_handoff_fields(st, transcript, now):
    """#4832/#4844: the four fixed fields -> STATE/handoff-fields.md, only
    when all four are there; else the reasons go to handoff-fields.log.
    Returns the problems ([] = written)."""
    fields = transcript_fields(transcript)
    fields["current task"] = task_now(st)
    probs = handoff_problems(fields)
    if probs:
        with open(os.path.join(st, "handoff-fields.log"), "a", encoding="utf-8") as f:
            f.write("%s refused: %s\n" % (now, "; ".join(probs)))
    else:
        write_atomic(os.path.join(st, "handoff-fields.md"), "written: %s\n" % now + format_handoff(fields))
    return probs


def fields_only():
    """Restart path: precompact-save-state.py --fields-only [TRANSCRIPT]. Best
    effort: refused fields are logged, never block the restart (exit 0)."""
    st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
    try:
        os.makedirs(st, exist_ok=True)
        t = (sys.argv[2] if len(sys.argv) > 2 else "") or newest_transcript()
        probs = write_handoff_fields(st, t, time.strftime("%Y-%m-%d %H:%M:%S"))
        print("handoff fields: " + ("written" if not probs else "refused: " + "; ".join(probs)))
    except OSError as e:
        print("handoff fields: error %s" % e)
    return 0


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--fields-only":
        return fields_only()
    try:
        d = json.load(sys.stdin)
        if not isinstance(d, dict):
            d = {}
    except ValueError:
        d = {}
    st = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
    try:
        os.makedirs(st, exist_ok=True)
        now = time.strftime("%Y-%m-%d %H:%M:%S")
        write_atomic(os.path.join(st, "precompact-state.md"),
                     "# State before compaction (%s)\ntrigger: %s\nsession: %s\ntranscript: %s\n" % (
                         now, str(d.get("trigger", ""))[:20], str(d.get("session_id", ""))[:60],
                         str(d.get("transcript_path", ""))[:300]))
        # #4832: fixed handoff fields; written only when all four are there.
        write_handoff_fields(st, d.get("transcript_path"), now)
        mark = os.path.join(st, "restart-wanted")
        if not os.path.exists(mark):
            write_atomic(mark, "%s PreCompact (%s)\n" % (now, str(d.get("trigger", ""))[:20]))
            with open(os.path.join(st, "restart-wanted.log"), "a", encoding="utf-8") as f:
                f.write("%d PreCompact hook\n" % time.time())
    except OSError:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
