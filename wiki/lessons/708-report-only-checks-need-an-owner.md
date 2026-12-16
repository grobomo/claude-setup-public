# Lesson: a report-only check needs an owner who acts on it, or the fix it names never happens (#708)

`tools/audit-manager-role` already printed "open issue not on the board (board adopt N)" for #630, #631 and #633. But it is report-only and runs weekly, and nobody read the line in time: the three worker-ok cards sat off the board for 10 h while two workers were idle (the router only routes board cards). The check knew the problem and even printed the exact fix command.

Fix: when a check's fix is safe, cheap and always the same, run the fix where the work happens instead of reporting it. `tools/dispatch-queued-cards` (runs every wake tick, before the router) now adopts each open worker-ok issue that is not on the board, skips `blocked` ones, and logs "adopted #N". Failures go to stderr and are retried next tick.

Check: for every report-only check, ask "who reads this line, and how soon?". If the answer is "nobody before the damage" and the suggested fix is mechanical, move the fix into a loop that already runs (keep the report as a backstop). If the fix needs judgement, give the report an owner: a card, a manager inbox line, not a log file.
