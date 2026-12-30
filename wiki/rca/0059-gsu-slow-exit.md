# 0059: gsu waited about 60 s for its audit before it returned
<!-- Index: RCA 0059: gsu slow exit || the audit ran inline after the last step; the setuid scan was the main cost; the audit now runs detached (#4137, part of #1728) -->

Found: 2026-12-29, card #4137, from the user: "Remove the sleep at the end of gsu runs ... just end the script when last step finishes". Part of #1728.

## Symptom
- Run 20261229-154504 (12 steps): steps ended 15:45:24, journal line "audit written" 15:46:23. For 59 s the terminal showed no prompt and no text.
- Not #3781 (the fifo wait in run_one): that wait is at most 3 s per step and only when a step leaves a child holding the pipe.

## Timings (worker host, 2026-12-29, run as a normal user, not root)
Measured with `time`; the audit() parts that cost time:
- `nice find / -xdev -type f ( -perm -4000 -o -perm -2000 ) -newer STAMP`: 13.4 s cold on this host (the card saw 23 s warm on the live host). It stats every file on the disk (inodes used: 940 000).
- `find /etc -xdev -newer STAMP`: 0.04 s.
- `journalctl --since @START SYSLOG_IDENTIFIER=sudo`: 0.05 s as a user. As root the journal is bigger (all users), so this is a lower bound.
- The rest (plan compare, runuser file copies, logger) is a few shell calls: well under 1 s.
Not done: a throwaway container as root. The root-only part (journal of all users) was not timed; the setuid scan does not depend on root, and it is the largest part by a factor of 100, so the conclusion holds.

## Cause chain
1. Why 59 s with no prompt? The script called audit() inline before printing its result box and exiting.
2. Why inline? The audit must be written before the run is done, so the first design ran it in line (v1). Nothing said the user waits for it.
3. Why is the audit slow? The setuid/setgid scan walks the whole disk (a full stat of every file); the other parts are cheap.
4. Why did nothing catch it? No test timed the exit, and the 5-min window runs hid it (their audit runs from the timer, not in the user's terminal).

## Options
- A. Cheaper scan (limit to bin and lib folders): misses a setuid file planted elsewhere. Rejected: the audit's job is to find exactly that.
- B. Skip the scan in gsu-run-only runs: a gsu-run step runs as root and can plant a setuid file too. Rejected.
- C (chosen). Keep the full audit, run it detached (audit_bg): the box prints at once, exit code is 0/4/5 as before. The detached job keeps fd 9 (the run lock) and a marker file, so the next grant waits up to 120 s for it instead of failing with "Another gsu run is in progress".
- Community opinion (rule 7): not asked; this is a plain shell pattern (background job that keeps a flock fd), no new tool.

## Fix
- modules/claude/gsu-run/claude-sudo-window.sh: audit_bg(), three gsu-run exit paths use it, box says "audit runs in the background; see audit.md". The journal line "audit written" is unchanged. The window path (expire, from the timer) still audits inline: it already runs detached.
- tests/test_gsu_exit_not_wait_for_audit.sh: a 6 s fake audit; the call returns in under 5 s, audit.md appears later, the marker is removed. Mutants (audit inline) fail.
