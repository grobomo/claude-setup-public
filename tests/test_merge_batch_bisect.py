"""Tests for tools/merge_batch_bisect.py (#1467)."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(
    __file__)), "..", "tools"))
import merge_batch_bisect as mb  # noqa: E402

fail = 0


def check(name, got, want):
    global fail
    if got == want:
        print(f"ok   {name}")
    else:
        print(f"FAIL {name}: want {want!r} got {got!r}")
        fail = 1


def run(prs, red):
    """Drive a batch to the end; CI is red iff a group has a red PR."""
    st, merged, back, other, rounds = mb.start(prs), [], [], [], 0
    while mb.next_group(st) is not None:
        rounds += 1
        g = mb.next_group(st)
        act, grp, st = mb.step(st, not set(g) & set(red))
        if act == "merge":
            merged += grp
        elif act == "send_back":
            back += grp
        elif act != "split":
            other.append((act, grp))
    return merged, back, other, rounds


m, b, o, r = run([1, 2, 3, 4], {3})
check("4 PRs, 3 red: 1 2 4 merged in order", m, [1, 2, 4])
check("4 PRs, 3 red: 3 sent back", b, [3])
check("4 PRs, 3 red: nothing else", o, [])
check("4 PRs, 3 red: 5 CI runs", r, 5)
check("green batch: one run", run([1, 2, 3, 4], set()), ([1, 2, 3, 4], [], [], 1))
check("all red: all sent back", run([1, 2, 3], {1, 2, 3})[1], [1, 2, 3])
check("3 PRs, 2 red", run([1, 2, 3], {2})[:2], ([1, 3], [2]))
check("single PR red", run([7], {7})[:2], ([], [7]))
check("empty batch", mb.next_group(mb.start([])), None)
check("cap k=4 is 3", mb.start([1, 2, 3, 4])["cap"], 3)
check("cap k=1 is 1", mb.start([1])["cap"], 1)
# The cap stops a split past log2(k)+1 rounds (state from a bad caller).
act, grp, _ = mb.step({"queue": [[1, 2]], "depth": [3], "cap": 3}, False)
check("depth at cap gives up", (act, grp), ("give_up", [1, 2]))
try:
    mb.step(mb.start([]), True)
    check("step on empty raises", "no error", "ValueError")
except ValueError:
    check("step on empty raises", "ValueError", "ValueError")
sys.exit(fail)
