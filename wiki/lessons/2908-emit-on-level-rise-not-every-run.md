# Lesson: emit a threshold event when the level rises, not on every timer run (#2908)
Topics: testing

A 15-min disk check that logged at every run above warn would hit the rule "2 in 1 h -> level 2" by itself. Log on the rise (new level > saved level) so one episode is one line. Test: below warn none, warn one, full one, same level again none, missing and failing log command still exit 0 (mutate the except to see it).
