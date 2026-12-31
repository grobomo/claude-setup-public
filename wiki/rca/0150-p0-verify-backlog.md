# RCA: Merged P0 cards piled up in Verify while workers idled in p0-standby
<!-- Index: RCA: P0 Verify backlog and idle workers || #4515, tools/pick-peer-verify -->

## Symptom
261 open p0-of-1728 cards sat in Verify while workers sat in p0-standby (#4515). The user (2026-12-30): workers should verify all cards, not the user, as a peer review with browser checks.

## Cause chain (5 whys)
1. Cards stayed in Verify. Why: only a user ok, or the QA watch timeout, ends a Verify card.
2. Why no worker did it: nothing hands a Verify card to a worker. Main has no peer-verify handling (no match for peer-verify in tools or modules).
3. Why workers idled: LOW-SUPPLY and P0-STANDBY (tools/worker-alarm) count only Queued cards, so a Verify backlog looked like "no P0 card".
4. Why that was built so: Verify was designed as the user's step (decision on QA watch, #396). When P0 merges went unattended the user step became the bottleneck.
5. Why nothing caught it: no signal named the Verify count next to idle workers.

## Fix
- tools/pick-peer-verify: picks the oldest open p0-of-N Verify card whose PR the worker did not build, prints `VERIFY-BACKLOG N` (the idle verdict reads it), and `--pass` / `--fail` end the card or file a p0-of-N problem card with the kept run.
- Test: tests/test_pick_peer_verify.sh (a mutant without the builder check fails).

## Open
- Done in #4637: --pass/--fail refuse the builder (exit 3); --count; the P0-STANDBY alarm line ends with "Verify backlog N".
- Fixed in #4637: `route-start WORKER --peer-verify` (prompt: pick, run the card's test steps, `--pass` or `--fail`) and the router start for a p0-standby worker while `pick-peer-verify --count` is above 0 (table peer_verifies, 10 min gap, ROUTE_PEER_VERIFY=off stops it). Still open: LOW-SUPPLY counting Verify; a remote worker gets no peer-verify run.
- Aligns with dl-7aa371f1 point 6 (future cards get a peer run before merge); this only drains the backlog.
- The tools/README.md bullet stays: tests/test_tools_readme.sh fails without it (every tools/ file is listed once).
