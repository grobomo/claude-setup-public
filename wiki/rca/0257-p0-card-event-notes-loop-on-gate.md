# RCA: P0 card event notes looped on claim gate refusals (#5213)
<!-- Index: RCA: P0 card event notes looped on claim gate refusals || #5213, dl-70249059, part of #1728 -->
Topics: board-and-github

## Symptom
From the card's 24 h evidence: tools/post-p0-card-events logged 2269 "post failed" lines for 41 cards; the claim gate logged 87 bursts of 20-26 refusals (1966 of 2305 "secretary say --as L4 claude" refusals); 23 close notes never reached #1728.

## Timeline
- #3685 added the poster; #3887 moved it to a 15-min clock job (decision 0267).
- #4456 (commit 6b906865a) switched it to the service voice, dead-letters refusals, caps other failures at 3 tries and batches more than 3 due notes into one.
- #5213 (this page) confirms the whys and closes the two gaps left.

## Cause chain (5 whys)
1. The note "#N TITLE: closed" posted in the default voice L4 claude, so the gate judged fixed machine text as a manager claim and wanted an Evidence entry. Confirmed: before 6b906865a, post_note called `say --no-ask #N TEXT` with no --as. Fixed by #4456.
2. merged_pr() read only the last 100 merged PRs, so older cards got no PR ref. Confirmed in code (`--limit 100`). Fixed here: `--search "#N in:title"`.
3. A refused post kept the old state and the same text was retried every run, no cap, exit 0. Confirmed in 46b35d7b0. Fixed by #4456 (dead-letter file, 3 tries).
4. tests/test_machine_posters_voice.sh checked a hand list of 3 files; the new poster was not on it. Fixed here: the test finds every tool a clock job runs that calls say and needs a voice or an allow-file line.
5. claim-gate.log rows hold only t, event, poster, so the bursts looked like manager posts. Not fixed here (see Prevention).

## Why tests missed it
The voice test was a hand list (why 4); the poster test faked gh returning everything, so the 100-PR limit never mattered.

## Why nobody noticed sooner (missing alarm?)
Exit 0 on a failed post and no caller in the gate log (why 5): no alarm could tell the bursts apart.

## Fix
#4456: voice, dead-letter, tries cap, batch (items a, c, f). This PR: PR search by card number (b), discovered voice test (d).

## Prevention
Left for a follow-up card: (e) caller and target ref in claim-gate.log rows, and a burst alarm; tools/dry-run-reminder posts fixed FAIL notes in the default voice (listed as a known gap in tests/machine-posters-voice.allow).

## System that prevents it
A new clock poster without a voice fails the test before push.
Enforced by: tests/test_machine_posters_voice.sh
Proof signal: 0 "post-p0-card-events: post failed" lines in 24 h of user journal after deploy

Check: bash tests/test_machine_posters_voice.sh
