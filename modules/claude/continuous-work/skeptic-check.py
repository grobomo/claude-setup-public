#!/usr/bin/env python3
"""Stop check: be skeptical, prove with evidence (#4709, part of #1728).

Reads the Stop hook JSON on stdin (transcript_path, last_assistant_message);
prints a block reason, or nothing. keep-working-on-stop.py runs it first.
The user's rule (chat 2026-12-31): do not agree with a claim, from the user
or from the web, before checking it; but do not ignore good advice either.

Two checks, both heuristics that fail open (any error prints nothing):
1. Agreement: the last direct chat of the user states something (not only a
   question), the reply opens by agreeing ("you're right", "good catch",
   "agreed", "correct", "yes,") and no checking tool call (Bash, Read, Grep,
   Glob, WebSearch, WebFetch, Agent) ran after that chat. A delegate command
   (tools/delegate) that repeats "the user said X" with no check before it is
   the same fault. A reply that says plainly it is unchecked passes.
2. Research gate: the turn ran web research (WebSearch, WebFetch, Reddit
   reader) and the reply recommends something: it needs a "Checked:" line
   (each adopted claim tested here, or labelled unverified) and a "Dissent:"
   line (the strongest counter-argument and why it is or is not taken).
"""
import json
import re
import sys

CHECK_TOOLS = {"Bash", "Read", "Grep", "Glob", "WebSearch", "WebFetch", "Agent", "Task"}
WEB_TOOLS = {"WebSearch", "WebFetch"}
AGREE = re.compile(r"^\W*(you'?re (absolutely |totally )?right|you are (absolutely )?right|"
                   r"good catch|great catch|agreed|correct|that'?s (right|correct|true)|"
                   r"exactly|yes\b[,.!])", re.I)
UNCHECKED = re.compile(r"\b(unchecked|not checked|not verified|unverified|"
                       r"haven'?t (checked|verified)|without checking)\b", re.I)
CLAIM = re.compile(r"\b(is|are|was|were|isn'?t|aren'?t|doesn'?t|don'?t|does|do|has|have|"
                   r"will|won'?t|can'?t|cannot|always|never|broken|works?|fails?)\b", re.I)
FEEDBACK = ("stop hook", "<", "[l4", "system-reminder", "caveat:")
DELEGATE = re.compile(r"tools/delegate\b")
USER_SAID = re.compile(r"\b(the user (said|says|told|wrote|confirmed)|user (said|says)|"
                       r"per the user|user confirmed)\b", re.I)
RECOMMEND = re.compile(r"\b(i recommend|recommendation|i suggest|my pick|we should|"
                       r"the best option|proposal)\b", re.I)
REDDIT = re.compile(r"summarize-reddit|reddit", re.I)

AGREE_REASON = ("SKEPTIC CHECK (#4709): your reply agrees with the user's claim ({}) but no "
                "checking tool call (Bash, Read, Grep, WebSearch, WebFetch) ran after their "
                "chat. Check the claim first (docs, code, command output), or say plainly "
                "that it is unchecked. Prove them wrong with evidence if it is untrue.")
DELEGATE_REASON = ("SKEPTIC CHECK (#4709): a delegate command repeats what \"the user said\" "
                   "and nothing was checked first. Check the claim against docs, code or "
                   "command output, then delegate with the evidence, or write in the "
                   "delegate text that the claim is unchecked.")
RESEARCH_REASON = ("SKEPTIC CHECK (#4709): this recommendation rests on web or community "
                   "claims and lacks {}. Add a line \"Checked:\" (each adopted claim tested "
                   "against docs, code or command output here, or labelled unverified) and a "
                   "line \"Dissent:\" (the strongest counter-argument found and why it is or "
                   "is not taken). Do not ignore good advice because it is online.")


def read_events(path):
    """Last 2 MB of the transcript as a list of dicts."""
    with open(path, "rb") as f:
        f.seek(0, 2)
        f.seek(max(0, f.tell() - 2_000_000))
        lines = f.read().decode("utf-8", "replace").splitlines()
    out = []
    for line in lines:
        try:
            out.append(json.loads(line))
        except ValueError:
            pass
    return out


def user_text(ev):
    """Text of a user event, '' for a tool_result-only one."""
    if ev.get("type") != "user":
        return ""
    c = (ev.get("message") or {}).get("content")
    if isinstance(c, str):
        return c
    return "\n".join(b.get("text", "") for b in c or []
                     if isinstance(b, dict) and b.get("type") == "text")


def is_chat(text):
    t = text.strip().lower()
    return bool(t) and not t.startswith(FEEDBACK)


def is_claim(text):
    """A statement, not only a question or a short command."""
    t = " ".join(text.split())
    if len(t) < 40 or t.endswith("?") and t.count(".") == 0:
        return False
    return bool(CLAIM.search(t))


def turn_calls(events):
    """(last chat text, [(tool name, command)] after it, in order)."""
    idx = -1
    for i, ev in enumerate(events):
        if is_chat(user_text(ev)):
            idx = i
    if idx < 0:
        return "", []
    calls = []
    for ev in events[idx + 1:]:
        c = (ev.get("message") or {}).get("content")
        if ev.get("type") == "assistant" and isinstance(c, list):
            calls += [(b.get("name", ""), str((b.get("input") or {}).get("command", "")))
                      for b in c if isinstance(b, dict) and b.get("type") == "tool_use"]
    return user_text(events[idx]), calls


def is_check(call):
    name, cmd = call
    return name in CHECK_TOOLS and not (name == "Bash" and DELEGATE.search(cmd))


def decide(data):
    msg = data.get("last_assistant_message") or ""
    chat, calls = turn_calls(read_events(data["transcript_path"]))
    if not chat:
        return ""
    # 1a. agreement with no check after the chat
    m = AGREE.match(msg.strip())
    if m and is_claim(chat) and not UNCHECKED.search(msg) and not any(map(is_check, calls)):
        return AGREE_REASON.format(m.group(0).strip(" ,.!"))
    # 1b. "the user said X" into a delegate with no check before it
    for i, (name, cmd) in enumerate(calls):
        if name == "Bash" and DELEGATE.search(cmd) and USER_SAID.search(cmd) \
                and not UNCHECKED.search(cmd) and not any(map(is_check, calls[:i])):
            return DELEGATE_REASON
    # 2. research gate
    web = any(n in WEB_TOOLS or (n == "Bash" and REDDIT.search(c)) for n, c in calls)
    if web and RECOMMEND.search(msg):
        miss = [k for k in ("Checked:", "Dissent:")
                if not re.search(r"^\W*" + k, msg, re.M | re.I)]
        if miss:
            return RESEARCH_REASON.format(" and ".join(miss))
    return ""


def main():
    try:
        why = decide(json.load(sys.stdin))
    except Exception:  # fail open
        return 0
    if why:
        print(why)
    return 0


if __name__ == "__main__":
    sys.exit(main())
