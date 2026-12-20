# Lesson: a card that names the P0 in its title but lacks the p0-of label is invisible under P0 (#1677)
Topics: workers testing

Under P0 the router routes only cards labeled p0-of-N, so #1426 and #1427 (#1420 S5, S6a) sat unseen while a worker idled in p0-standby (#1420). The router now prints "#N names #P but lacks p0-of-P" while a worker is in p0-standby and queues one secretary item per card. It never labels: "from #N" cards can be non-P0 features (#1616).

Test trap: a startable labeled sub-card in the fixture ends the standby, so the check never runs. Block it, and run three ticks so a "once only" mutation shows (two ticks passed the mutant).

Check: `bash tests/test_route_p0_sub.sh` (U1, U2).
