# 0027: gsu runs approved plan steps itself (sudo window v4)
<!-- Index: 0027: gsu runs approved plan steps (sudo window v4) || (old name; now "gsu run", see 0030) -->

Status: accepted 2026-12-08 (user request, claude-comms#7). Extends
[0013](0013-narrow-sudo-for-fixed-scripts.md); does not replace it.

## Context
The user asked: "make the commands you need me to run managed by gsu ...
show me any scripts you want to run. Then they'll run when I type yes",
plus instructions on the same page ("like copying the code"). Some steps
must run in the user's own terminal anyway: the FSS verification key
must never be stored on the server, and Claude's transcripts are.

## Options
A. Keep v3: the plan is text only; the user types commands by hand.
B. gsu runs `$ gsu-run` lines from the plan as root after "yes".
C. Separate root scripts per task, installed one by one.

## Choice: B
- Same trust as the window itself (a window allows ALL as root), but
  narrower: only the exact lines the user read run, once, in order.
- Line types: `$ gsu-run`, `$ gsu-run-private` (output on screen only,
  for secrets), `$ gsu-pause TEXT` (wait for Enter), next to the
  existing `$ sudo` lines for Claude. First failure stops everything.
- Fixed with it: v3 showed the plan file, then copied it after "yes";
  Claude could have changed it in between. v4 reads it once (as the
  user, so a symlink cannot expose root-only files), strips control
  codes, and shows, archives and runs that one copy.
- Risk accepted: a plan line is a root shell command. The user's
  reading of the plan is the review, as for `$ sudo` lines today.
