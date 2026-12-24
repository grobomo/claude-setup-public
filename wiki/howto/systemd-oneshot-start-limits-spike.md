# Spike: start limits and OnFailure= for oneshot timers (#2743)
<!-- Index: Spike: start limits and OnFailure= for oneshot timers (#2743) || measured result, part of #1728 -->

Question (open check in the Phase 2 sub-plan of #1728): a oneshot service fails and a timer fires it faster than `StartLimitBurst` / `StartLimitIntervalSec` allow. What happens? Measured on systemd 257 (AlmaLinux 10), user units (`systemctl --user`), no sudo. Fixtures were named `spk2743-*`, in `~/.config/systemd/user`, logs in /tmp, all removed afterwards.

Docs: `man systemd.unit` (StartLimitIntervalSec=, StartLimitBurst=, OnFailure=), `man systemd.service` (Type=oneshot), `man systemd.timer` (OnUnitActiveSec=).

## Fixture
Failing service: StartLimitIntervalSec=60, StartLimitBurst=3, OnFailure=spk2743-onfail.service, Type=oneshot, ExecStart appends "run" to a log and `exit 1`. The OnFailure unit logs `$MONITOR_SERVICE_RESULT`. Timer: OnActiveSec=1, OnUnitActiveSec=5 (a fire every 5 s, so 12 fires per interval, 4x the burst).

```
systemctl --user daemon-reload
systemctl --user start X-fail.timer
sleep 45
cat /tmp/X-runs /tmp/X-onfail
```

## 1. Does the timer keep firing?
Yes. The timer stayed `active` and kept its 5 s rhythm during the whole limit window (journal: a start request every 5 s from 13:37:10 to 13:37:51, `list-timers` still showed a NEXT time). The limit only refuses the service start; it never stops the timer.

## 2. Does the service get "start-limit-hit"?
Yes, in effect. Runs 1-3 executed (3 lines in the runs log). Every later fire was refused with the journal line `spk2743-fail.service: Start request repeated too quickly.` followed by `Failed to start`. The command never ran for those. `systemctl --user show -p Result` still said `Result=exit-code` and `ActiveState=failed`: the word "start-limit-hit" is not shown as Result here; read the journal line instead. Once the 60 s interval passed (after 13:38:10) the service ran again: the logs grew from 3 to 6 runs. So with a timer, a start limit is a pause, not a permanent stop.

## 3. Does OnFailure= fire?
- On every real failure: yes. 3 runs gave 3 OnFailure runs, each with `MONITOR_SERVICE_RESULT=exit-code` (journal: `Triggering OnFailure= dependencies.`).
- On the limit hit: no. The 7+ refused starts added no OnFailure run (still 3 until the interval expired). After it expired, 3 more runs gave 3 more, total 6 and 6.

Gotcha: a timer with a failing job and a burst limit can be silent: refused starts are visible only in the journal, and OnFailure= does not announce them. Alert on the count of failures, or on "repeated too quickly" in the journal, not only on OnFailure=.

## Result for the plan
Measured (#2743, systemd 257, user units): with a failing oneshot fired faster than StartLimitBurst, the timer keeps firing, the service runs only Burst times per interval then is refused ("Start request repeated too quickly", Result stays exit-code), and OnFailure= fires on each real failure but not on refused starts; the service resumes after the interval.
