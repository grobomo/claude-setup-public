#!/usr/bin/env python3
"""test_note_case_watch.py (#3960, part of #1728): note case watch.

(1) A linked note with an answering comment is answered and posted
once. (2) A second pass posts nothing. (3) An unlinked note is not
watched. Machine comments and comments older than the note are not
answers. PASS/FAIL lines, exit 1 on any failure.
"""
import atexit, os, shutil, sys, tempfile

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import notes_chain as nc  # noqa: E402
import note_case_watch as w  # noqa: E402

fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name
          + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


state = tempfile.mkdtemp(prefix="ncw-")
atexit.register(shutil.rmtree, state, True)

linked = nc.add(state, "Is the backup done?")
unlinked = nc.add(state, "When is the deploy?")
nc.link_case(state, linked, 501)
t0 = nc.notes(state)[0]["at"]
CASES = {501: [
    {"body": "old text", "at": t0 - 10, "author": "u"},
    {"body": "[L4 router] status", "at": t0 + 1, "author": "u"},
    {"body": "x", "at": t0 + 1, "author": "ci[bot]"},
    {"body": "Yes, it finished at noon.", "at": t0 + 2, "author": "u"},
]}
asked = []
posts = []


def comments(case):
    asked.append(case)
    return CASES.get(case, [])


def post(nid, text, case):
    posts.append((nid, text, case))


got = w.watch_once(state, comments, post)
check("1 linked note answered", got == [linked], got)
check("1 posted once", posts == [(linked, "Yes, it finished at noon.",
                                  501)], posts)
fold = {n["id"]: n for n in nc.notes(state)}
check("1 note status answered", fold[linked]["status"] == "answered",
      fold[linked])
check("1 answer is the human comment",
      fold[linked]["answer"] == "Yes, it finished at noon.",
      fold[linked]["answer"])

w.watch_once(state, comments, post)
check("2 second pass posts nothing", len(posts) == 1, posts)

check("3 unlinked note not watched", asked == [501], asked)
check("3 unlinked note still open", fold[unlinked]["status"] == "open",
      fold[unlinked])
check("3 no post for unlinked", all(p[0] != unlinked for p in posts),
      posts)

late = nc.add(state, "Any news?")
nc.link_case(state, late, 502)
CASES[502] = [{"body": "<!-- marker -->", "at": 9e12, "author": "u"}]
check("machine-only case: no answer",
      w.watch_once(state, comments, post) == [] and len(posts) == 1, posts)

print("FAIL" if fails else "PASS", "test_note_case_watch:",
      len(fails), "failures")
sys.exit(1 if fails else 0)
