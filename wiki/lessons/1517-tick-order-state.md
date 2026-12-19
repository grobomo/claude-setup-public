# Lesson: in the router tick, check which step fills the data before you read it (#1517)
Topics: workers testing

The empty-split check runs in split_check, but the worker verdicts (who is in p0-standby) are filled later, in assign. Reading self.verdict there always saw no idle worker, so the item would never fire. The fix reads STATE/p0-standby-seen.json, written by the last full assign.

- Before using a field of the router object, find the line that fills it (`grep -n "self.verdict\[" tools/route-cards-to-workers`) and the step order in main (`step("...")` lines).
- A test that runs whole ticks (tests/test_route_split_count.sh) catches this; a unit call with hand-filled fields would not.
