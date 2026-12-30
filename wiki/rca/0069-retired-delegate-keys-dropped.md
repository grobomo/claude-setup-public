# 0069: retired delegate keys were dropped with no record
<!-- Index: RCA 0069: retired delegate keys left no record || fixed in #4174 (dl-f956ce9d), part of #1728 -->

Found: 2026-12-29, planner draft dl-f956ce9d. Part of #1728.

## Symptom
A free run reported 77 retired delegate keys. 45 had no trace on recent cards, PRs or commits, and 10 of those were user priority (example dl-6faec814, "Chat Stop x does nothing"). The 45 overstates the loss: some keys were built without naming the key (dl-bc714386 became #3787).

## 5 whys
1. Why did 2 claims give no card? A claim is handed to a standby worker; the worker may end the run before posting (limits, a split run, a stop). The claim counts even when no card follows.
2. Why did a split run file nothing, or file without the key? route-start --split asks for several keys for one worker (#3787); the cards it files need not name the key, and the planner-ticks "posted" row is written only by the planner path. So a built key looks unbuilt.
3. Why was retire silent? #3735 printed one stderr line from pick. Nothing keeps stderr, and the counts file only holds numbers, so no one could list what was retired.
4. Why was a user key retired like any other? The retire test ignored priority; "user" only sorted the key first (#3868), so the most wanted keys burned their 2 claims first.
5. Why did no test catch it? The tests of #3735 checked that a key is not offered again, never that anything is left behind, and no test combined priority with the claim limit.

## Options (rule 7)
Reddit: not asked; the fix is internal state. A: raise the claim limit (hides it, still silent). B: print a louder stderr line (nobody reads it). C: append a row to a file next to the claims and let worker-alarm read it; spare user keys (chosen). D: auto-file a card per retired key (a write to the board from a lock-held picker; too much for one change).

## Fix (#4174)
- p0_step.py appends one row {key, kind, claims, priority, t} to CLAIMS.retired the first time pick sees a key retired (deduped by key, kind, count). `free` stays read-only.
- A user-priority key is never retired. It stays in supply; each claim past the limit adds a "user-overclaimed" row, the escalation.
- tools/worker-alarm raises RETIRED-KEY for rows younger than ALARM_RETIRED_H (48 h); the manager wake reads the alarms.
- Test: tests/runner/test_p0_step_retire_record.py; mutants that drop the record write or the user exemption fail it.
- The 10 live user keys: see the PR (the planner state is not readable by a worker).

## Held-back path (#4309)
On 2026-12-30 split #1728 held back dl-74404fc6 because it shares modules/comms-app/serve-comms-app.py with dl-83ac4d68. The key reached 4 claims with no card: tools/route-start SPLIT_RULES asks for files no other sub-task touches, and p0_step counted every claim, so a key the split refused burned claims.
Options (rule 7; Reddit not asked, internal state): A: blocked-card path in route-start (touches files the sibling card dl-d13b9da2 edits). B (chosen): p0_step skips, for one pick, any key whose delegate text names a path already named by a key it picked; the skipped key keeps its count. Only p0_step changes. Follow-up if A is still wanted: a separate card.
Test: tests/runner/test_p0_step_shared_file.py; a mutant that drops the skip fails it. Limit: only paths written as dir/file.ext in the delegate title or fact count; `free` still lists all free keys.
