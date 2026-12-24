# Spike: start limits and OnFailure= for oneshot timers (#2743)
<!-- Index: Spike: start limits and OnFailure= for oneshot timers (#2743) || measured result, part of #1728 -->

Question (open check in the Phase 2 sub-plan of #1728): a oneshot service fails and a timer fires it faster than `StartLimitBurst` / `StartLimitIntervalSec` allow. What happens? Measured on systemd 257 (AlmaLinux 10), user units (`systemctl --user`), no sudo. Fixtures were named `spk2743-*`, in `~/.config/systemd/user`, logs in /tmp, all removed afterwards.

Docs: `man systemd.unit` (StartLimitIntervalSec=, StartLimitBurst=, OnFailure=), `man systemd.service` (Type=oneshot), `man systemd.timer` (OnUnitActiveSec=).

## Fixture
Files in `~/.config/systemd/user` (the real names; removed afterwards). `spk2743-fail.service`:

```
[Unit]
StartLimitIntervalSec=60
StartLimitBurst=3
OnFailure=spk2743-onfail.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c \
  'echo run >> /tmp/spk2743-runs; \
  exit 1'
```

`spk2743-onfail.service`:

```
[Service]
Type=oneshot
ExecStart=/bin/sh -c \
  'echo "$MONITOR_SERVICE_RESULT" \
  >> /tmp/spk2743-onfail'
```

`spk2743-fail.timer`:

```
[Timer]
AccuracySec=1s
OnActiveSec=1
OnUnitActiveSec=5

[Install]
WantedBy=timers.target
```

**Lesson:** a timer's default `AccuracySec=` is 1 min, so fires get coalesced and the 5 s rhythm is lost (a first try fired only every ~15-45 s). Set `AccuracySec=1s` for any timing test.

Commands (first window, then the second wait; `S` and `T` are shell variables to keep lines short, a `\` line continues the command):

```
S=spk2743-fail.service
T=spk2743-fail.timer
systemctl --user daemon-reload
systemctl --user start $T
sleep 45
cat /tmp/spk2743-runs \
  /tmp/spk2743-onfail
systemctl --user show $S \
  -p Result,ActiveState
journalctl --user --since "-46s" \
  --no-pager | grep spk2743
sleep 30
cat /tmp/spk2743-runs \
  /tmp/spk2743-onfail
systemctl --user stop $T
```

Counts: the interval is 60 s but the first 45 s window holds 8 fires (14:14:49 to 14:15:31, one every 6 s: 5 s plus the 1 s run). Fires 1-3 ran, fires 4-8 (5) were refused. The 60 s limit window opened at the first run (14:14:49) and ended at 14:15:49; the second `cat` (at 14:16:03) shows 6 runs.

Output after `sleep 45` (the two logs, then `show`):

```
run
run
run
exit-code
exit-code
exit-code
Result=exit-code
ActiveState=failed
```

Journal, same time (host name and date cut; `F:` stands for `spk2743-fail.service:`, and a long line goes on in the indented line below it). The first 3 fires are the same 7 lines each (shown once), then the refused ones:

```
14:14:48 Started spk2743-fail.timer.
14:14:49 Starting
  spk2743-fail.service...
14:14:49 F: Main process exited,
  code=exited, status=1/FAILURE
14:14:49 F: Failed with result
  'exit-code'.
14:14:49 Failed to start
  spk2743-fail.service.
14:14:49 F: Triggering OnFailure=
  dependencies.
14:14:49 Starting
  spk2743-onfail.service...
14:14:49 Finished
  spk2743-onfail.service.
(same 7 lines at 14:14:55, 14:15:01)
14:15:07 F: Start request repeated
  too quickly.
14:15:07 F: Failed with result
  'exit-code'.
14:15:07 Failed to start
  spk2743-fail.service.
(same 3 lines at 14:15:13, :19,
  :25, :31)
```

Output of the second `cat` (14:16:03, the two logs):

```
run
run
run
run
run
run
exit-code
exit-code
exit-code
exit-code
exit-code
exit-code
```

The journal lines of the 3 resumed runs (after 14:15:49) were not kept from the spike run, and this follow-up (#2759) could not re-run it: workers may not start systemd units. The 3 new `run` and `exit-code` lines above are the evidence that the runs and their OnFailure= runs resumed.

## 1. Does the timer keep firing?
Yes. The timer stayed `active` and kept its 6 s rhythm (5 s `OnUnitActiveSec=` plus the 1 s run) during the whole limit window (journal: a start attempt every 6 s from 14:14:49 to 14:15:31). The limit only refuses the service start; it never stops the timer.

## 2. Does the service get "start-limit-hit"?
Yes, in effect. Runs 1-3 executed (3 lines in the runs log). Every later fire was refused with the journal line `spk2743-fail.service: Start request repeated too quickly.` followed by `Failed to start`. The command never ran for those. `systemctl --user show -p Result` still said `Result=exit-code` and `ActiveState=failed`: the word "start-limit-hit" is not shown as Result here; read the journal line instead. Once the 60 s interval passed (after 14:15:49) the service ran again: the logs grew from 3 to 6 runs by 14:16:03. So with a timer, a start limit is a pause, not a permanent stop.

## 3. Does OnFailure= fire?
- On every real failure: yes. 3 runs gave 3 OnFailure runs, each with `MONITOR_SERVICE_RESULT=exit-code` (journal: `Triggering OnFailure= dependencies.`).
- On the limit hit: no. The 5 refused starts added no OnFailure run (still 3 until the interval expired). After it expired, 3 more runs gave 3 more, total 6 and 6.

Gotcha: a timer with a failing job and a burst limit can be silent: refused starts are visible only in the journal, and OnFailure= does not announce them. Alert on the count of failures, or on "repeated too quickly" in the journal, not only on OnFailure=.

## Result for the plan
Measured (#2743, systemd 257, user units): with a failing oneshot fired faster than StartLimitBurst, the timer keeps firing, the service runs only Burst times per interval then is refused ("Start request repeated too quickly", Result stays exit-code), and OnFailure= fires on each real failure but not on refused starts; the service resumes after the interval.
