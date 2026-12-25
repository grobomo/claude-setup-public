# Lesson: a master-log emitter that runs hourly needs its own repeat state, because the log only collapses repeats for 10 minutes (#2936)
Topics: testing general
<!-- Index: Lesson: hourly emitters need their own repeat state (#2936) -->

`tools/master-log add` collapses a line with the same fingerprint only inside a 10 minute window (REPEAT_WINDOW). An hourly clock job that re-found the same stuck card would write a new card.stuck line every run, and the rule "3 in 24 h -> level 3" would fire on a card that was stuck once.

What I did in `tools/emit-stuck-card-lines`: a small state file (card number -> last write) so a card is written at most once per hour, dropped when the card leaves Now. The test runs the second pass 30 minutes later, past the 10 minute collapse, so it proves the tool's own state and not master-log's. A test that runs twice in the same second passes even with the state removed.

Other points: "no change" must include PR activity (a card can sit still while its PR moves), and a failed board or PR read exits 1 with no line, because a guess here acts at level 2.

Also (#2589 fix): the 15-min user-job lane had no budget left (sum/4 + max = 1500 s of 1500 s), so the hourly job lives in the 1-min fast lane with `every: 60`. A tool run by the clock has no git cwd: `gh pr list` needs `-R REPO` (REPO from board.env).
