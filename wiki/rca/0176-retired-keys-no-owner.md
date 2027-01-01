# RCA: five retired delegate keys had no card and the alarm dropped them a...
<!-- Index: RCA: five retired delegate keys had no card and the alarm dropped them a... || #4741 -->

## Symptom
five retired delegate keys had no card and the alarm dropped them after 48 h

## Timeline
The worker alarm said RETIRED-KEY: 6 delegate keys retired with no card for 1782 min. Five keys (dl-62689361, dl-d0f43775, dl-d1b2c3c3, dl-d444328c, dl-d7c2a383) had kind retired, 2 claims, built=0. The alarm counted rows under 48 h, so later they vanished from it.

1. Why no card? p0_step retires a key after 2 claims with no post and writes a CLAIMS.retired row, nothing more.
2. Why? Only user keys got an actor: file_user_cards (#4447).
3. Why is that not enough? For other keys the only actor was the alarm, read by the manager; a row or an alarm is not an owner (lesson 4447).
4. Why did the alarm go quiet? It dropped rows older than ALARM_RETIRED_H (48 h), card or not.
5. Why did no test catch it? Tests checked a retired key leaves a row and leaves the alarm once named, never that it stays while unnamed or that a card is filed.

No test combined an old retired row with no card, or a retired non-user key with the filer.

The alarm existed, but its window hid the keys after 48 h; the fix removes the window.

- The filer (file_user_cards) also files one Queued card per retired non-user key with no card title, body, commit or built-keys row naming it (cardless_retired_keys in modules/runner/p0_step.py).
- A key whose request text equals that of an already carded key is a twin: no card; CLAIMS.carded holds "twin of KEY" (dl-62689361 and dl-d1b2c3c3 both read '#3900 step 6').
- tools/worker-alarm keeps a retired key until a card or commit names it; ALARM_RETIRED_H is gone.
- Tests: tests/runner/test_p0_step_retired_cards.py, tests/test_worker_alarm_retired_keys.sh; a mutant that drops the twin skip fails the first.

Every retired key now has an actor (a card) and the alarm holds until one exists. Twin detection is exact text equality: a near-twin gets its own card, the safe side.
