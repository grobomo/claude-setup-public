# RCA: transcript cap only set at account creation (#4360)
<!-- Index: RCA: transcript cap only at first run || #4360, part of #1728 -->
Topics: workers testing

## Symptom
On 2026-12-30 the manager account had no cleanupPeriodDays and 11039 .jsonl.gz files older than 7 days (896 MB); / was at 88%. Decision 0287 (#4150) said every account gets a 7-day cap.

## Cause chain (5 whys)
1. The key was missing. Why: set-transcript-retention.sh ran only from prepare-claude-first-run.sh, once at account creation.
2. Why existing accounts were skipped: the change was a first-run step; nothing re-ran it for accounts made earlier.
3. Why the .gz prune never repeated: it lives in the same script, so it also ran once. Gzipped transcripts are not cleaned by Claude Code, so they must be pruned daily.
4. Why no check caught it: the deploy-main live check only ran `test -f` on the script, not its effect.
5. Why workers are also uncovered: cleanups.timer is installed only by install-continuous-work.sh (one account); workers install the units in worker-user-units.txt, which has no cleanups.

## Fix
- run-cleanups.sh: daily job set-transcript-retention (86400 s, 2m) for the account's own HOME.
- tools/run-worker-start-prep: same script for worker accounts, at most once per 24 h (they have no cleanups.timer).
- Test: tests/test_cleanups_transcript_retention.sh (fake HOME, real job line; mutation: dropping the job fails it).
- Live check tests the effect: the key in settings.json and no .jsonl.gz older than 8 days.
