"""#4715 (dl-39e590a9): Stop checks for "be skeptical, prove with evidence".
Called by keep-working-on-stop.py. reason(data) returns "" or a block text.
 1. Agreement: the reply agrees with a user chat that states a claim, and
    no checking tool ran after that chat.
 2. Delegate: "the user said ..." went into a command with no earlier check.
 3. Research: a recommendation built on community or web sources has no
    "Checked:" line and no "Dissent:" line. A "Research file: PATH" line
    naming a file that passes modules/claude/research/research-gate counts
    as both (#5051).
Asked once per turn: a second stop in the same turn (stop_hook_active) passes.
"""
import json
import os
import re
import subprocess

AGREE = re.compile(r"(?im)^[\s*_>#-]*((you'?re|you are) (absolutely |completely )?right|good catch|"
                   r"agreed\b|correct\b|exactly\b|yes,)")
RESEARCH_FILE = re.compile(r"(?im)^[\s*_>#-]*research file:\s*(\S+\.md)\b")
GATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "research", "research-gate")
UNCHECKED = re.compile(r"(?i)\b(unchecked|not checked|unverified|have not checked|haven'?t checked)\b")
CHECK_TOOLS = {"Bash", "Read", "Grep", "Glob", "WebSearch", "WebFetch"}
USER_SAID = re.compile(r"(?i)\bthe user (said|says|wrote|told)\b")
SOURCES = re.compile(r"(?i)\b(reddit|r/[a-z0-9_]+|stack ?overflow|stack ?exchange|server ?fault|"
                     r"hacker ?news|community opinion|blog post|web search)\b")
RECOMMEND = re.compile(r"(?i)\b(i recommend|recommend(ed|ation)?|i suggest|best option|"
                       r"i('| wi)ll (pick|choose|go with)|my pick|the plan is)\b")
CHECKED = re.compile(r"(?im)^[\s*_>#-]*checked:")
DISSENT = re.compile(r"(?im)^[\s*_>#-]*dissent:")

AGREE_REASON = ("AGREEMENT WITHOUT A CHECK (#4715). Your reply agrees with the "
                "user's claim, but no tool ran after their message. Check the claim "
                "first (Bash, Read, WebSearch), or say plainly it is unchecked. "
                "If the evidence says they are wrong, say so and show it. Asked once.")
DELEGATE_REASON = ("UNCHECKED CLAIM DELEGATED (#4715). A command repeats \"the user "
                   "said ...\" with no check before it. Verify the claim first and "
                   "pass the evidence, or mark it unverified. Asked once.")
RESEARCH_REASON = ("RESEARCH WITHOUT CHECKED/DISSENT (#4715). A recommendation rests "
                   "on community or web claims. Add {} Checked: each adopted claim "
                   "tested against docs, code or command output, or labelled "
                   "unverified. Dissent: the strongest counter-argument, and why it "
                   "is or is not taken. Asked once.")


def turn(path):
    """(last user text, [(tool name, command)] after it) from the transcript tail."""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 2_000_000))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except (OSError, TypeError):
        return "", []
    calls, text = [], ""
    for line in reversed(lines):
        try:
            d = json.loads(line)
            c = d.get("message", {}).get("content")
        except (ValueError, AttributeError):
            continue
        if d.get("type") == "user":
            t = c if isinstance(c, str) else " ".join(
                str(b.get("text", "")) for b in c or []
                if isinstance(b, dict) and b.get("type") == "text")
            if t.strip():
                text = t
                break
        elif d.get("type") == "assistant" and isinstance(c, list):
            calls = [(b.get("name"), str((b.get("input") or {}).get("command", "")
                                         or (b.get("input") or {}).get("subagent_type", "")))
                     for b in c if isinstance(b, dict) and b.get("type") == "tool_use"] + calls
    return text, calls


def is_check(name, cmd):
    if name == "Agent":
        return "web-fetch" in cmd or "scan-files" in cmd
    return name in CHECK_TOOLS and not USER_SAID.search(cmd)


def claim(text):
    """A chat that states something: 5+ words, not a question, not hook feedback."""
    t = text.strip()
    return (len(t.split()) >= 5 and not t.endswith("?") and "SELF-CHECK" not in t
            and not t.startswith(("Stop hook", "<system-reminder", "<task-notification")))


def research_file_ok(msg):
    """#5051: a reply that names a research agent file (Research file: PATH)
    that passes research-gate carries its own Checked/Dissent evidence."""
    m = RESEARCH_FILE.search(msg)
    if not m:
        return False
    p = os.path.expanduser(m.group(1))
    try:
        r = subprocess.run(["python3", "-I", GATE, p], capture_output=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return False
    return r.returncode == 0


def reason(data):
    if data.get("stop_hook_active"):
        return ""
    msg = data.get("last_assistant_message") or ""
    text, calls = turn(data.get("transcript_path"))
    if text and claim(text) and AGREE.search(msg) and not UNCHECKED.search(msg) \
            and not any(is_check(n, c) for n, c in calls):
        return AGREE_REASON
    seen = False
    for n, c in calls:
        if n == "Bash" and USER_SAID.search(c) and not seen:
            return DELEGATE_REASON
        seen = seen or is_check(n, c)
    if SOURCES.search(msg) and RECOMMEND.search(msg) and not research_file_ok(msg):
        has_c, has_d = bool(CHECKED.search(msg)), bool(DISSENT.search(msg))
        if not (has_c and has_d):
            what = " and ".join(w for w, ok in (("a Checked: line", has_c), ("a Dissent: line", has_d)) if not ok)
            return RESEARCH_REASON.format(what + ".")
    return ""
