"""One rule table: which answer buttons the conversation state gets (#284).

Used by the app (serve-comms-app.py) and by `secretary say` (to check
the ask marker it sends). Pure functions, no I/O, no GitHub calls.

Input: comment bodies NEWEST FIRST, and whether the card sits in the
board column "Verify". Output: Pick(state, buttons, k, total).

A marker with 2-5 options and none meaning explain/why also gets a
last button "Explain first" (#420).

Rules, first match wins (the table is RULES at the bottom):
  question  Claude's newest comment with <!-- ask: a|b --> markers that
            the user has not answered yet -> those options. Each later
            user comment answers one marker, in order. A newer Claude
            comment without a marker ends the question (#101).
            The list's red dot skips a marker that is exactly ok|problem:
            that is a test prompt, not a decision (#551, is_test_prompt).
  test      Claude's newest comment is the newest of all, has no open
            question, and says it shipped / is ready to test (or the
            card is in Verify) -> "ok tested it, it works" | "test failed".
  none      "blocked" / "waits on CI" / "not ready" (even in Verify, #413),
            or anything else (a new user comment re-picks: no stale buttons).
"""
import re
from collections import namedtuple

# #2673: a marker asks only when it ends its line (only spaces and an optional CR
# after its "-->", #2684), so a bullet that quotes one - "<!-- ask: ok|problem -->"
# or `...` - is not an ask. Text before it on the line is fine: senders
# write "Pick one. <!-- ask: a|b -->". (?:(?!-->).) keeps one match
# inside one marker.
ASK = re.compile(r"<!--\s*ask:\s*((?:(?!-->).)*?)\s*-->[ \t]*\r?$",
                 re.S | re.M)
# #421: "[Ln]" / "[Ln service]" (n 1-4) is ours too; same shape as tools/secretary.
CLAUDE_RX = re.compile(r"\[(?:claude|router|L2|L[1-4] [a-z][a-z0-9-]*)\]")
TEST_BUTTONS = ["ok tested it, it works", "test failed"]
MAX_BUTTONS = 6
MAX_LABEL = 40
EXPLAIN = "Explain first"   # #420: the user can ask why before deciding
EXPLAIN_RX = re.compile(r"\b(explain|why)\b", re.I)
TEST_RX = re.compile(r"\b(please (check|try|test)|try it|test it|ready to test"
                     r"|waiting for (a |your )?test)\b", re.I)

# Nothing to test yet: no test buttons, even in the Verify column (#413).
NOT_READY_RX = re.compile(r"\b(blocked|not (yet )?ready|(waits?|waiting) (on|for) (the )?(ci|checks?|merge)"
                          r"|until (the )?(ci|checks?)\b)", re.I)

# #4155/#4176: the prompt rule for a quoted question ("> [AUTHOR, TIME] text").
# serve-comms-app.py RECEPTION_PROMPT must stay a plain literal (tools/
# write-receptionist-rules reads it with ast.literal_eval), so it holds a
# copy; tests/test_reply_quote_author.py fails if the copy drifts from this.
QUOTE_RULE = ("A question that starts with a line '> [AUTHOR, TIME] text' is "
              "about that quoted message: answer about what its author "
              "claimed. Do not apologize for a message you did not write "
              "(an update is from the router or a worker, not from you). "
              "A request to change a quoted message goes to its author (an "
              "update -> the update writer, a worker -> that worker), never "
              "to your own replies (#4524). ")

Pick = namedtuple("Pick", "state buttons k total")
NONE = Pick("none", [], 0, 0)


def is_claude(body):
    return bool(CLAUDE_RX.match(ASK.sub("", body or "").lstrip()))


def options(marker):
    """'a | b' -> ['a', 'b']. One long option (more than 3 words) is a
    hint for free text ("reply in a comment"), not a button."""
    opts = [a.strip() for a in marker.split("|") if a.strip()][:MAX_BUTTONS]
    if len(opts) == 1 and len(opts[0].split()) > 3:
        return []
    if 2 <= len(opts) <= 5 and not any(EXPLAIN_RX.search(o) for o in opts):
        opts.append(EXPLAIN)
    return opts


def is_test_prompt(buttons):
    """#551: True for the buttons of an ask marker whose options are
    exactly ok|problem (any case or order): a test prompt (the How-to-test
    post), not a decision. The marker is one syntax with two meanings."""
    return sorted(b.lower() for b in buttons if b != EXPLAIN) == ["ok", "problem"]


def rule_question(bodies, in_verify):
    answers = 0
    for b in bodies:
        if not is_claude(b):
            answers += 1
            continue
        qs = ASK.findall(b)
        if qs and answers < len(qs):
            return Pick("question", options(qs[answers]), answers + 1, len(qs))
        break
    return None


def rule_test(bodies, in_verify):
    if not bodies or not is_claude(bodies[0]) or ASK.search(bodies[0]):
        return None
    if NOT_READY_RX.search(bodies[0]):
        return None
    if in_verify or TEST_RX.search(bodies[0]):
        return Pick("test", list(TEST_BUTTONS), 0, 0)
    return None


RULES = (rule_question, rule_test)


def pick(bodies, in_verify=False):
    for rule in RULES:
        p = rule(bodies, in_verify)
        if p:
            return p
    return NONE


def check_marker(marker):
    """Problems with one ask marker's text (the part between 'ask:' and
    '-->'), as a list of strings; empty = it matches the table."""
    bad = []
    raw = [a.strip() for a in marker.split("|")]
    if not marker.strip():
        return ["empty ask marker"]
    if any(not a for a in raw):
        bad.append("empty option")
    opts = [a for a in raw if a]
    if len(opts) > MAX_BUTTONS:
        bad.append(f"more than {MAX_BUTTONS} options")
    if len({a.lower() for a in opts}) != len(opts):
        bad.append("duplicate option")
    if any(len(a) > MAX_LABEL for a in opts):
        bad.append(f"option longer than {MAX_LABEL} characters")
    return bad


# #440: the user runs no commands except gsu (tracked, no
# copy-paste). Anything else: Claude runs it, or wraps it as a gsu step.
USER_COMMANDS = ("gsu",)
# A fence whose info string is one of these (or empty) holds commands;
# ```text / ```diff / ```json ... hold output or diagrams to read
# (CommonMark info string: https://spec.commonmark.org/0.31.2/#info-string).
SHELL_INFO = ("sh", "bash", "shell", "console", "zsh")
# "type": RHEL has /usr/bin/type, Ubuntu not (#785)
BUILTINS = ("cd", "export", "source", "sudo", ".", "type")
# "rn": the phone's ssh alias (iSH), never on PATH here (#800)
ALIASES = ("rn",)


def _is_command(word):
    """True when word runs as a command: a builtin, alias or on PATH."""
    import shutil
    return word in BUILTINS + ALIASES or bool(re.fullmatch(r"[\w./~-]+", word)
                                    and shutil.which(word))
TEST_STEPS_RX = re.compile(r"(\[[^\]]*\]\s*)?how to test", re.I)


def bad_commands(text):
    """Command lines the user would have to run, other than gsu (#440,
    one rule for `secretary say`/done/remind and report-ask-answers).
    Command lines: inside ``` fences with a shell info string, in any
    text; inside bare ``` fences, lines whose first word is a command
    (builtin or on PATH), so reports, tables and diagrams pass; and lines indented 2+ spaces in "How to test" texts
    whose first word is a command (steps written as "  cmd", #420;
    an indented "Expected: ..." line is prose, #784). -> list of offending lines."""
    out, fence, cmd, bare = [], False, False, False
    steps = bool(TEST_STEPS_RX.match(text.strip()))
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("```"):
            fence = not fence
            info = s[3:].strip().lower()
            bare = fence and not info
            cmd = fence and info in SHELL_INFO
            continue
        w = line.split()[0] if line.split() else ""
        step = (not fence and steps and re.match(r"^ {2,}\S", line))
        if (bare or step) and _is_command(w):
            pass
        elif not cmd:
            continue
        if w and w not in USER_COMMANDS:
            out.append(" ".join(line.split()))
    return out


def ask_summary(body, limit=240):
    """#5117: the question of a Claude comment in plain words for the
    Open asks page: no markers, no [tag], the first sentence or two,
    cut at `limit` characters. Pure; never calls a model."""
    t = re.sub(r"<!--.*?-->", "", body or "", flags=re.S)
    t = re.sub(r"^\s*\[[^\]]{1,40}\]\s*", "", t)
    t = " ".join(t.split())
    if len(t) <= limit:
        return t
    cut = t[:limit]
    i = max(cut.rfind(". "), cut.rfind("? "))
    return cut[:i + 1] if i > 60 else cut.rstrip() + "..."
