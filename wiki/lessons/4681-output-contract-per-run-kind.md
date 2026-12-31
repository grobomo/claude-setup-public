# Lesson: a flag added to every run must be checked against each run kind's own output contract (#4681)
Topics: workers testing

#4519 added `--json-schema` to all worker runs; split runs, whose prompt asks for a cards JSON block in the last message, then filed no cards. When a change alters how every run ends, list the run kinds (card, split, assign-step, peer-verify) and test the command each one starts with, not only that the flag exists.
