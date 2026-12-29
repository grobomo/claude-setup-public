"""#4119 (RCA 0053 chain A): the post waits for the time left in the
tick less the reserve for the steps after it, not a fixed 60 s slot.
Claim-gate p90 for big posts is 86.6 s, so a 90 s post must fit when
the tick has the time; the assert sum still holds."""
import os
import sys
import time
from importlib.machinery import SourceFileLoader

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
START = os.path.join(D, "modules", "runner", "start-planner-run")
for k in ("PLANNER_POST_TIMEOUT_S", "PLANNER_RUN_BUDGET_S",
          "PLANNER_REVISE_TIMEOUT_S"):
    os.environ.pop(k, None)
mod = SourceFileLoader("spr_deadline", START).load_module()
fails = []


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def budget(left, reserve):
    mod.RUN_START = time.monotonic() - (mod.RUN_BUDGET_S - left)
    return mod.post_budget_s(reserve)


first, second = mod.RESERVE_FIRST_POST_S, mod.RESERVE_SECOND_POST_S
check(first == mod.REVISE_TIMEOUT_S + mod.POST_TIMEOUT_S, f"first {first}")
b = budget(1000, first)
check(b >= 90, f"a 90 s post fits with 1000 s left: cap {b}")
check(b <= 1000 - first, f"leaves revise + post 2: cap {b}")
b = budget(1000, second)
check(990 - second <= b <= 1000 - second, f"post 2 leaves post 3: {b}")
b = budget(1000, 0)
check(990 <= b <= 1000, f"a repost gets all time left: {b}")
b = budget(200, first)
check(b == mod.POST_TIMEOUT_S, f"short on time: its 60 s slot: {b}")
b = budget(20, first)
check(b <= 20, f"never past the tick: {b}")
check(budget(-5, 0) == 1, "no time left: 1 s")
mod.POST_CAP_S = 6
check(budget(1000, 0) == 6, "PLANNER_POST_TIMEOUT_S caps it (tests)")
sys.exit(1 if fails else 0)
