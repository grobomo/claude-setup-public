# Lesson: a run killed by the usage limit is not the card's failure (#676)

PRs 442, 448 and 458 each lost both fix runs to "You've hit your weekly limit"; the cap then fired 3 alerts. A counter that is bumped before the start (so a failed start still burns a round) must be given back when the cause was outside the work. The router's own limits check reads the shared statusline, not the worker's account, so the run still started. Fix: read the worker's last message, give the run back, and pause that worker until the reset time in the message (STATE_DIR/LIMIT-ONE/NAME), reusing the existing start gate `worker_stopped`.

Check: `bash tests/test_route_fix_cap.sh` (cases lim-1 to lim-7); mutate the give-back or the pause and see it fail.
