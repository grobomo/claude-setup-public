# Lesson: a silent cut before a validator makes the validator report a wrong cause (#2082)
Topics: shell-and-scripts testing

tools/approve-pr cut REASON to 1000 chars before the evidence gate read it. A long note lost its last Evidence line halfway through a path, and the gate said "saved output file missing" for a file that existed: 4 refused tries on PR 1819.

Rule: never truncate input before you validate it. Refuse with the real cause instead ("reason is N chars, max 1000: shorten it"). Cut only output that nothing checks afterwards (log lines, display).

Check: tests/test_approve_pr.sh, a 1001-char reason is refused with the length message.
