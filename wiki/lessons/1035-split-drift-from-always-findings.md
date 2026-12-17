# Lesson: a drift hash must skip fields that change every run, and a bad state the baseline may already hold needs its own always-on check (#1035)

The root scan JSON (#258 phase 3) has a time stamp, audit hits "since the last run" and scan errors. Hashing the whole file made every run look like drift. So the guard hashes only the stable part (`ROOT_SCAN_VOLATILE` lists what is left out) and checks the volatile parts on their own: file older than 1 h, audit hits, errors.

The second half: drift only says "different from the baseline". A sudoers file with mode 666 or a broken `visudo -c` that was already there when the user approved the baseline would never show as drift. Those states are wrong on any day, so they are checked every run, outside the baseline compare.

Check: a mutation that puts `time` back into the hash fails test 9 ("nothing changed: clean"); a baselined bad mode still gives a `root-scan` finding (test 12b takes the baseline with the bad file present).
