# Lesson: format a weekday in the user's zone, and test it with the server in another zone (#447)

The app's usage line shows the weekday the weekly limit resets ("68% week -> Thu"). The first version used `time.localtime()`, which is the server's zone. On this server that is the same as the user's zone, so every test passed, but a server or CI runner on UTC would show the wrong day near midnight.

Rule: when a time is shown to a person, convert it to their zone explicitly: `datetime.datetime.fromtimestamp(epoch, zoneinfo.ZoneInfo("America/Chicago"))` (Python docs: https://docs.python.org/3/library/zoneinfo.html). Then test with a fixed epoch near midnight and the process forced to another zone (`TZ=UTC`), with a fixed expected day. A test that computes the expected day with `date` on the same machine agrees with the bug.

Gotcha found while checking the mutant: `git checkout -- FILE` restores the last commit, so it also wipes uncommitted edits. Commit (or copy to a `mktemp -d` dir) before mutating.

Check: epoch 1765756800 is Mon 00:00 UTC. `TZ=UTC python3 -c 'import time;print(time.strftime("%a",time.localtime(1765756800)))'` prints Mon; the zoneinfo version prints Sun (US7 in test_serve_comms_app.sh).
