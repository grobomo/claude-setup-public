"""#1631: board admin_log keeps the header, appends one line, keeps 60;
admin_close sends old days' admin cards to Done.
Usage: python3 -I tests/test_board_admin_log.py"""
import importlib.machinery, importlib.util, os, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tools", "lib"))
ld = importlib.machinery.SourceFileLoader("board", os.path.join(ROOT, "tools", "board"))
spec = importlib.util.spec_from_loader("board", ld)
board = importlib.util.module_from_spec(spec)
ld.exec_module(board)

body = {"v": "[L4] Daily admin card.\n"}
calls = []

def fake_gh(*a, **k):
    calls.append(a)
    if a[:2] == ("issue", "view"):
        return body["v"]
    if a[:2] == ("issue", "edit"):
        body["v"] = a[a.index("--body") + 1]
        return ""
    raise AssertionError(a)

board.gh = fake_gh
board.card_repo = lambda n, d: "o/r"
board.conf = lambda: {"REPO": "o/r"}
fail = 0

def check(name, ok):
    global fail
    print(("PASS  " if ok else "FAIL  ") + name)
    fail += not ok

board.admin_log("5", "restart session")
board.admin_log("5", "merge   sweep")
lines = body["v"].splitlines()
check("1 header kept, two lines in order", lines[0] == "[L4] Daily admin card."
      and lines[1].endswith(" restart session") and lines[2].endswith(" merge sweep") and len(lines) == 3)
check("2 line format '- HH:MM TZ text'", lines[1].startswith("- ") and lines[1][4] == ":")
for i in range(61):
    board.admin_log("5", f"t{i}")
lines = body["v"].splitlines()
check("3 61 more entries keep 60, header kept, oldest cut",
      len(lines) == 61 and lines[0].startswith("[L4]") and lines[1].endswith(" t1")
      and lines[-1].endswith(" t60"))
check("4 only issue view and issue edit were called (no comment)",
      {c[:2] for c in calls} == {("issue", "view"), ("issue", "edit")})

# #1631 step 4: day 2: the day-1 card goes to Done through the mover
class FakeBoard:
    def __init__(self, items):
        self._items, self.moved = items, []
    def items(self):
        return self._items
    def move(self, n, status, say=True, user_asked=False):
        self.moved.append((n, status, user_asked))

def card(n, title, state="OPEN", status="Queued"):
    return {"content": {"number": n}, "title": title, "state": state, "status": status}

day = [card(5, "Manager admin 2026-12-27", status="Now"), card(6, "Manager admin 2026-12-28"),
       card(7, "Manager admin 2026-12-26", "CLOSED", "Done"), card(8, "Fix the thing"),
       card(9, "Manager admin 2026-12-25", status="Queued"),
       card(10, "Manager admin 2026-12-24", "CLOSED", "Queued")]
fb = FakeBoard(day)
got = board.admin_close(fb, "6")
check("5 day 2: old open admin cards (5, 9) move to Done by the mover",
      got == [5, 9] and fb.moved == [(5, "Done", True), (9, "Done", True)])
check("6 today's card, a closed one and other cards are left alone",
      all(m[0] not in (6, 7, 8, 10) for m in fb.moved))
fb = FakeBoard([card(6, "Manager admin 2026-12-28")])
check("7 day 1 (no older card): nothing moves", board.admin_close(fb, "6") == [] and fb.moved == [])
sys.exit(1 if fail else 0)
