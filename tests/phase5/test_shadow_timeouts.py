"""Time limits of the replies shadow fit the unit (#2169).
Run: python3 -I tests/phase5/test_shadow_timeouts.py"""
import os
import re
import unittest

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")


def rd(*p):
    with open(os.path.join(R, *p)) as f:
        return f.read()


class T(unittest.TestCase):
    def test_sum_below_unit_timeout(self):
        unit = int(re.search(r'start-clock-job" shadow-tick replies (\d+) ', rd("modules/clock/user-jobs-fast.d/phase5-shadow-tick")).group(1))
        tick = rd("modules/phase5/shadow_tick.py")
        call = int(re.search(r"^DRAFT_CALL_TIMEOUT_S = (\d+)", tick, re.M).group(1))
        mx = int(re.search(r'"PHASE5_DRAFT_MAX", "(\d+)"', tick).group(1))
        tool = int(re.search(r"^DRAFT_TIMEOUT_S = (\d+)", rd("tools/draft-shadow-reply"), re.M).group(1))
        self.assertLess(tool, call)
        self.assertLess(mx * call + 60, unit)
        self.assertLess(mx * call, 900)  # #2696
        dsr = rd("tools/draft-shadow-reply")
        chk = int(re.search(r"^CHECK_TIMEOUT_S = (\d+)", dsr, re.M).group(1))
        self.assertLess(2 * tool + 2 * chk, call)  # two drafts, two checks


if __name__ == "__main__":
    unittest.main()
