# 0175: Phase 1 exit gaps: accept the claim race time, handoff as a journal entry, keep both claim-race parts local
<!-- Index: 0175 Phase 1 exit gaps || claim race accepted, handoff journal entry, CI size (#2122) -->
Topics: hub
Status: accepted (manager decisions 2026-12-22, card #2122, part of #1728)

## Context

The Phase 1 exit report (wiki/howto/phase1-exit-report.md, #2114) listed gaps: the claim race took 64.5 s against the plan's 30 s mark, and two open questions of wiki/plans/rebuild-phase-1.md (where a handoff lives; how big the claim race is in CI) had no answer in the repo.

## Options and choice

1. Claim race time. Options: tune the hub now, or accept. Choice: accept. The manager's run on the same host took 12.5 s, and 10 runs in a row on 2026-12-22 had a median of 12.29 s (report update, #2122). So 65 s was host load. Tune only if a 10-run median goes over 30 s.
2. Handoff. Options: a file (the old way, RCA 0009) or a journal entry of type `handoff`. Choice: journal entry, as proposed; wiki/plans/rebuild-phase-4.md and tests/hub/test_store.py already use it.
3. CI size. Options: shrink the race for CI, or keep both parts (1000 threads on one task; 1000 tasks with 8 workers). Choice: keep both in tools/local-tests.d/hub-claim-race-1783.conf; a run takes about 12 s.

## Why

Each choice rests on a measurement or on what the repo already uses. Rule 7 (community check): not done, because none of these is a practice question.
