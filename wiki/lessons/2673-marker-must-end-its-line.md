# Lesson: a machine marker should count only where a sender puts it (its own line end), not wherever its text appears (#2673)
Topics: comms-app

A bullet that quoted `"<!-- ask: ok|problem -->"` counted as an ask and moved a P0 card to Verify. The regex matched the marker anywhere. Fix: the marker must end its line. Second gotcha: callers checked a plain substring (`ASK in text`) next to the regex, so the two disagreed (one crashed with IndexError). Gate every caller on the one shared regex.
