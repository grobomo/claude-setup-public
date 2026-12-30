#!/usr/bin/env python3
"""test_relay_line.py (#4216): relay_line gives one short line per
case update; an answer item comes back whole.
PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "relay_line", os.path.join(HERE, "..", "relay_line.py"))
rl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rl)

failed = 0


def check(name, ok, got=""):
    global failed
    print(("PASS " if ok else "FAIL ") + name
          + ("" if ok else f": {got!r}"))
    failed += 0 if ok else 1


# Fixture shaped like a #1728 outbox comment and its card title.
TITLE = ("dl-9952446b: Comms app relay: one short plain line per"
         " case update, pure module first (part of #1728)")
BODY = ("[L4 router] PR merged, card closed.\n\n" + "detail " * 300)

line = rl.relay_line(4216, TITLE, BODY, "closed")
check("one line", "\n" not in line, line)
check("under 80 chars", len(line) < 80, line)
check("has number", "Case #4216" in line, line)
check("has topic", "(Comms app relay" in line, line)
check("says closed", line.endswith("is closed."), line)
check("no dl- key", "dl-" not in line, line)
check("no part-of", "part of" not in line, line)
check("no tag", "[L4" not in line, line)

tagged = rl.relay_line(3411, "[L4 router] dev and staging plan",
                       BODY, "verify")
check("tag stripped",
      tagged == "Case #3411 (dev and staging plan) moved to Verify.",
      tagged)

check("test kind", rl.relay_line(1, "x", "", "test").endswith(
    "needs your test."))
check("reply kind", "new reply" in rl.relay_line(1, "x", "", "reply"))
check("unknown kind", "has an update" in rl.relay_line(1, "x", "", "?"))
check("empty topic", rl.relay_line(7, "dl-0123abcd", "", "closed")
      == "Case #7 is closed.")
check("link", rl.relay_line(7, "a b", "", "closed", "URL").endswith(
    " URL"))
check("word cut", not rl.topic("aaa " * 30).rstrip(".").endswith(" a"))

ans = "Yes: the staging box is ready.\nSecond line."
check("answer whole", rl.relay_line(5, TITLE, ans, "answer") == ans)

# #4287: plain_note
NOTE = ("dl-728e13b5: covered, the janitor delegate already "
        "holds the git/restic check and the jsonl log")
GOOD = ("No new work: the helper Claude that cleans up already "
        "checks backups (restic, a backup tool) and writes a "
        "jsonl log (a log file). A card is being filed.")
seen = []


def fake(out):
    def f(prompt, note):
        seen.append((prompt, note))
        if isinstance(out, Exception):
            raise out
        return out
    return f


got = rl.plain_note(NOTE, fake(GOOD))
check("plain: rewritten", got == GOOD, got)
check("plain: no dl- key", "dl-" not in got, got)
check("plain: restic explained", "restic, a backup" in got, got)
check("plain: jsonl explained", "jsonl log (a log" in got, got)
check("plain: prompt asks #N and jargon",
      "#N" in seen[0][0] and "jargon" in seen[0][0])
check("plain: raw note sent", seen[0][1] == NOTE)
check("fallback: error", rl.plain_note(NOTE, fake(OSError())) == NOTE)
check("fallback: empty", rl.plain_note(NOTE, fake("  ")) == NOTE)
check("fallback: None", rl.plain_note(NOTE, fake(None)) == NOTE)
check("fallback: key kept", rl.plain_note(
    NOTE, fake("Covered by dl-728e13b5.")) == NOTE)
check("fallback: non-ascii", rl.plain_note(
    NOTE, fake("caf\u00e9")) == NOTE)
check("plain: capped", len(rl.plain_note(
    NOTE, fake("word " * 500))) <= rl.PLAIN_MAX)

print(f"failed {failed}")
sys.exit(1 if failed else 0)
