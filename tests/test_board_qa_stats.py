"""#3260: board qa_stats counts open Verify cards, due past, no watch,
and qa-close cap hits in the last day. Usage: python3 -I tests/test_board_qa_stats.py"""
import importlib.machinery, importlib.util, os, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tools", "lib"))
ld = importlib.machinery.SourceFileLoader("board", os.path.join(ROOT, "tools", "board"))
board = importlib.util.module_from_spec(importlib.util.spec_from_loader("board", ld))
ld.exec_module(board)

NOW = time.mktime(time.strptime("2026-12-30 12:00:00", "%Y-%m-%d %H:%M:%S"))
def card(n, st, state="OPEN"):
    return {"status": st, "state": state, "content": {"number": n}}
items = [card(1, "Verify"), card(2, "Verify"), card(3, "Verify"), card(4, "Verify", "CLOSED"),
         card(5, "Now"), card(6, "Verify"), card(7, "Verify")]
rows = [["1", str(int(NOW) - 10), ""], ["2", str(int(NOW) + 999), ""], ["5", "1", ""], ["7", str(int(NOW) - 5000), ""]]
log = ["2026-12-30 11:00:00 secretary: qa-close: 4 left for later (cap)",
       "2026-12-30 11:30:00 secretary: other",
       "2026-12-28 11:00:00 secretary: qa-close: 9 left for later (cap)"]
fail = 0
def check(name, ok):
    global fail
    print(("PASS  " if ok else "FAIL  ") + name)
    fail += not ok
out = board.qa_stats(items, rows, {"6"}, log, NOW)
check("verify now 4 (closed, Now and log issue left out), due past 2, no watch 1",
      out[0] == "Verify now: 4, due past 2, no watch 1")
check("one cap hit inside the day", out[1] == "qa-close cap hits (1 day): 1")
sys.exit(1 if fail else 0)
