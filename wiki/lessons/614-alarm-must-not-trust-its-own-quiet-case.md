# Lesson: an alarm's "quiet on purpose" branch must still check the outcome (#614)

worker-alarm returned early when the router said "limits" (no starts on purpose). On 2026-12-15 all three workers sat idle with 27 worker-ok cards Queued and the app said "Alarm: OK". The early return was right for "do not nag about a stuck PR", wrong for "nothing is happening". Likewise the app built worker rows only from status files, so a worker without a readable file had no row at all, not an idle one.

Rule: derive the row/alarm from the list of things that SHOULD exist (workers in the heartbeat), not from the files that happen to be there. And an excuse (limits) may silence the cause alarms, never the outcome alarm (idle + work waiting).

Check: tests I1-I7 in tests/test_worker_alarm.sh; CS15s in the app tests.
