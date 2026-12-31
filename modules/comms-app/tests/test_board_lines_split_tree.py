#!/usr/bin/env python3
"""test_board_lines_split_tree.py (#2080): board_lines() in
serve-comms-app.py feeds split_tree.tree with real-shaped lines.
board_lines() = other_columns() (the cached `board list` of Verify,
Pending approval, Parked, Done) + board-snapshot.txt (active cards).
Fresh cache file, so no board call runs. Usage: python3 -I THIS_FILE"""
import atexit, importlib.util, os, shutil, sys, tempfile

d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
app.STATE = d
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


open(os.path.join(d, "board-snapshot.txt"), "w").write(
    "#10 [Now] Big job {claude2}\n"
    "#11 [Queued] Part A (part of #10) {worker-ok}\n"
    "#14 [Queued] Other card\n")
open(os.path.join(d, "reception-board.txt"), "w").write(
    "#12 [Verify] Piece of A (part of #11)\n"
    "#13 [Done] Part B (part of #10)\n")
lines = app.board_lines()
check("lines come from both files", len(lines) == 5, lines)
t = app.split_tree.tree(lines, 10)
check("tree over real lines: A, piece of A, B",
      [(x["n"], x["depth"], x["status"]) for x in t]
      == [(11, 1, "Queued"), (12, 2, "Verify"), (13, 1, "Done")], t)
check("plain card: no sub-cards", app.split_tree.tree(lines, 14) == [])
os.remove(os.path.join(d, "board-snapshot.txt"))
check("no snapshot: other columns still read", len(app.board_lines()) == 2)
print("failed", len(fails))
sys.exit(1 if fails else 0)
