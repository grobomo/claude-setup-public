#!/usr/bin/env python3
"""Stop check: the manager asks the user nothing but goals or a login
(#4783, plan dl-2894f24f, part of #4347).

The user's rule (direct chat 2026-12-30 13:28 CST): "dont ask me for
anything except realignment on my goals or authentication i have to do".
Reads the Stop hook JSON on stdin (last_assistant_message); prints a block
reason, or nothing. keep-working-on-stop.py runs it. Heuristic, fails open.

An ask is a sentence ending in "?" that speaks to the user ("you", "your",
"Should I", "Shall I", "Want me to", "OK to") or a numbered list under an
"open questions" / "questions" heading. It passes when it names a goal
(goal, vision, priority, realign) or a login step (login, log in, auth,
sign in, credential). Quoted text is not an ask: lines starting with ">",
code blocks and text inside double quotes are dropped first, so a report
that quotes a question passes. Each block is one line in
STATE_DIR/ask-gate-blocks.jsonl (ts, session, question) for the daily count
in session facts.
"""
import json
import os
import re
import sys
import time

ADDRESS = re.compile(r"\b(you|your)\b|^\W*(should|shall|may|can) i\b|"
                     r"^\W*(want me to|ok to|okay to)\b", re.I)
ALLOWED = re.compile(r"\b(goals?|vision|priorit\w*|realign\w*|log ?in|login|"
                     r"sign ?in|auth\w*|credentials?)\b", re.I)
# A heading only: "Questions", "## Open questions", "Questions:" -- the
# words alone, optional # or ** marks, optional colon (review nit, #4783).
HEADING = re.compile(r"^(#+\s*|\*\*)?(open )?questions?(\*\*)?\s*:?(\*\*)?\s*$", re.I)
NUMBERED = re.compile(r"^\s*\d+[.)]\s+\S")
REASON = ("ASK GATE (#4783): your reply asks the user: \"{}\". The user's rule "
          "(2026-12-30): ask only for goal realignment or a login they must do. "
          "Decide it yourself, record the decision (card comment or decision "
          "record) and go on. If it truly is a goal or a login question, name "
          "the goal or the login step in the question.")


def strip_quotes(text):
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    text = re.sub(r"`[^`\n]*`", " ", text)
    text = re.sub(r"\"[^\"\n]*\"", " ", text)
    return "\n".join(ln for ln in text.splitlines() if not ln.lstrip().startswith(">"))


def asks(text):
    """Questions to the user in the reply, in order."""
    out = []
    lines = strip_quotes(text).splitlines()
    under = False
    for ln in lines:
        s = ln.strip()
        if not s:
            continue
        if HEADING.match(s) and not NUMBERED.match(s):
            under = True
            continue
        if under and NUMBERED.match(s):
            out.append(s)
            continue
        under = False
        for q in re.findall(r"[^.!?\n]*\?", s):
            q = q.strip()
            if ADDRESS.search(q):
                out.append(q)
    return out


def decide(msg):
    bad = [q for q in asks(msg) if not ALLOWED.search(q)]
    return bad[0] if bad else ""


def log_block(sid, q):
    st = os.environ.get("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup"))
    try:
        os.makedirs(st, exist_ok=True)
        with open(os.path.join(st, "ask-gate-blocks.jsonl"), "a", encoding="utf-8") as f:
            f.write(json.dumps({"ts": int(time.time()), "session": sid, "question": q[:200]}) + "\n")
    except OSError:
        pass


def main():
    try:
        data = json.load(sys.stdin)
        q = decide(data.get("last_assistant_message") or "")
    except Exception:  # fail open
        return 0
    if q:
        log_block(str(data.get("session_id", "?"))[:8], q)
        print(REASON.format(q[:160]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
