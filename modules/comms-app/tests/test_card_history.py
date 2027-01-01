#!/usr/bin/env python3
"""test_card_history.py (#4666, part of #1728): card history module.

A fake card with 150 bot notes, 3 user comments and 1 PR gives the
milestone lines (newest last, CST, with source links), the 3 user
comments in full and one fold line. PASS/FAIL lines, exit 1 on failure.
"""
import os, sys

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import card_history as ch  # noqa: E402

fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


tags = ["[L4 router]", "[L4 planner]", "[status]"]
comments = [{"at": "2026-12-31T%02d:%02d:00Z" % (10 + i // 60, i % 60),
             "author": "bot", "body": tags[i % 3] + " note %d" % i}
            for i in range(150)]
user = ["Why is this slow?\nSecond line.", "ok go on", "Use the blue one."]
for i, b in enumerate(user):
    comments.append({"at": "2026-12-31T1%d:30:00Z" % (2 + i),
                     "author": "user", "body": b, "url": "#c%d" % i})
comments.append({"at": "2026-12-31T16:00:00Z", "author": "bot",
                 "body": "[L4 router] Pick one? <!-- ask: q1 -->"})
events = [  # given out of order on purpose
    {"at": "2026-12-31T15:00:00Z", "kind": "merged", "url": "#9001"},
    {"at": "2026-12-31T09:00:00Z", "kind": "carded", "by": "manager",
     "text": "flood of notes", "url": "#4666"},
    {"at": "2026-12-31T10:00:00Z", "kind": "started", "by": "claude2"},
    {"at": "2026-12-31T11:00:00Z", "kind": "pr_opened", "url": "#9001"},
    {"at": "2026-12-31T12:00:00Z", "kind": "ci_red", "url": "#9001"},
    {"at": "2026-12-31T13:00:00Z", "kind": "sent_back",
     "text": "test red", "url": "#9001"},
    {"at": "2026-12-31T14:00:00Z", "kind": "ci_green", "url": "#9001"},
    {"at": "2026-12-31T14:30:00Z", "kind": "noise"},
]
r = ch.build(events, comments)
m = r["milestones"]
check("7 milestones, unknown kind dropped", len(m) == 7, m)
check("oldest first, newest last", m[0].startswith("2026-12-31 03:00 CST carded")
      and " merged " in m[-1], m)
check("carded line has who, why, link",
      m[0] == "2026-12-31 03:00 CST carded by manager: flood of notes -- #4666", m[0])
check("sent back has reason", any("sent back: test red -- #9001" in x for x in m), m)
ppl = r["people"]
check("3 user comments + 1 open question", len(ppl) == 4, len(ppl))
check("user comments in full", [p["body"] for p in ppl[:3]] == user, ppl)
check("open question kept", ppl[-1]["question"] and "Pick one?" in ppl[-1]["body"], ppl[-1])
check("150 bot notes fold into one line", r["fold"] == "150 automated notes", r["fold"])
check("no bot note shown unfolded", not any("note " in p["body"] for p in ppl), ppl)
check("no bot notes -> no fold", ch.build([], [])["fold"] is None)
check("summer time is CDT", ch.when("2026-07-01T12:00:00Z") == "2026-07-01 07:00 CDT")
print("FAIL: %d" % len(fails) if fails else "all passed")
sys.exit(1 if fails else 0)
