"""#1631: board admin_log keeps the header, appends one line, keeps 60.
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
# step 4 (day end): day 2 rollover closes the day-1 card by the normal mover
today, old = "Manager admin 2031-01-02", "Manager admin 2031-01-01"
items = [
    {"title": old, "state": "OPEN", "labels": ["manager"], "content": {"number": 5}},
    {"title": today, "state": "OPEN", "labels": ["manager"], "content": {"number": 6}},
    {"title": "Manager admin 2030-12-31", "state": "CLOSED", "labels": ["manager"], "content": {"number": 4}},
    {"title": "Manager admin 2031-01-01", "state": "OPEN", "labels": [], "content": {"number": 7}},  # no manager label
    {"title": "Manager admin notes", "state": "OPEN", "labels": ["manager"], "content": {"number": 8}},
]
moved = []
b = board.Board.__new__(board.Board)
b.items = lambda rank=False: items
b.move = lambda n, st, **k: moved.append((n, st, k))
b.admin_rollover(today)
check("5 rollover: only the open older labelled admin card goes to Done", moved == [("5", "Done", {})])
check("6 is_admin_card: exact title and manager label only",
      board.is_admin_card(old, ["manager"]) and not board.is_admin_card(old, [])
      and not board.is_admin_card("Manager admin 2031-01-01 x", ["manager"]))
# the real mover: an open admin card may go to Done; another open card may not
for n in ("prior_drop", "snapshot_set", "master_log", "clear_own_task", "qa_set"):
    setattr(board, n, lambda *a, **k: None)
board.qa_rows = lambda: []
board.ensure_stub = lambda *a: False
gh_calls = []
board.gh = lambda *a, **k: gh_calls.append(a) or ""
m = board.Board.__new__(board.Board)
m._status, m.c = {}, {"REPO": "o/r"}
m.option = lambda st: ("Done", "x")
m.set_status = lambda *a: None
def card(title, labels):
    m.find = lambda n, rank=False: {"id": "i", "title": title, "state": "OPEN",
                                    "labels": labels, "status": "Queued"}
card(old, ["manager"])
m.move("5", "Done", say=False)
check("7 mover: open admin card -> Done closes the issue", any(c[:2] == ("issue", "close") for c in gh_calls))
card("Other task", ["manager"])
try:
    m.move("9", "Done", say=False); refused = False
except SystemExit:
    refused = True
check("8 mover: another open card is still refused", refused)
sys.exit(1 if fail else 0)
