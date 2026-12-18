# Lesson: a daily budget with no hourly pace is gone by morning, and oldest-first starves new work (#1284)
Topics: workers

L2 dispatch had a cap of 30 runs a day, spent from 00:02 to 05:16 on the oldest backlog cards (lowest number first). From 05:53 every router tick logged "dispatch cap reached" (321 lines) and cards filed during the day waited 15+ hours (#1275, #1278).

What fixed it: (1) inside a priority, newest card first, so today's cards come before the backlog; (2) an allowance by clock hour, ceil(MAX/24) runs per hour, summed so far (unused hours carry over), never above MAX; (3) the "cap/paced" line is printed once per hour (a marker file), not every tick. A card L2 said "no" to was already not re-asked until its title or body changes (hash marks in STATE/dispatch); tests N1-N5 pin it.

Check: any capped resource that a timer spends greedily needs a pace and a newest-first order; test it with a fake clock (L1_NOW_HOUR) and 40 cards against a cap of 30.
