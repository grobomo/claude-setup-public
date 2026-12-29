# 0045: the disk alarm stayed quiet for 13 days at critical
<!-- Index: RCA 0045: disk alarm quiet while critical || a closed level card ended the alarm; now one new card when closed and still critical (#4086) -->

Found: 2026-12-29, planner draft dl-fbfc0434, card #4086 (part of #1728, #3765).

## Symptom
Root hit 92% on 2026-12-29 00:04 and was 91% later. The monitor state was level 3, cleaned True. The last level card was #749 (Critical: Disk at 90%), closed 2026-12-16. No card for 13 days.

## Cause chain
1. Why no card? check-disk-usage.py posts only when the level goes up (now > old); at level 3 nothing is higher.
2. Why not re-post later? The level re-arms only below --rearm 65. The disk never fell that far.
3. Why did closing #749 not matter? The script never looked at its card; "no repeat" was kept by state alone (#720: avoid a card every 15 min).
4. Why was a closed card taken as "handled"? Nobody decided it: the state was the only memory, and a person closing a card is not a fix.
5. Why did nothing catch it? Tests covered "no repeat" and "re-arm", never "card closed, disk still critical".

## Options (rule 7)
- A. Re-post when the card is closed and the level holds (chosen).
- B. Repeat at a fixed interval at critical. Alertmanager has repeat_interval for this (prometheus.io/docs/alerting/latest/configuration/, read 2026-12-29). Simple, but posts a duplicate while a card is open, which is the noise #720 avoided.
- C. A comment on the open card when use rises N points. Useful, but it does not help once the card is closed; a possible later step.
Reddit: asked via broker (no Reddit access here). Community opinion not yet read.

## Choice
A. The state keeps the number of the last card ("card"). At level 3 and use at or above --critical, each run asks `tools/board is-open N`: closed (exit 1) posts one new critical card; open or a failed check posts nothing. A state with no card number (written before this change) posts one card, which records its number. Why: the card is the thing a person sees; its open/closed state is the user's own "handled" signal, so no timer to tune, and a gh failure never creates a duplicate.

## Tests
modules/monitoring/disk-monitor/tests/test_disk_alarm_closed_card.sh fakes the board check. A mutation that drops the closed-card test fails the "card closed" case.
