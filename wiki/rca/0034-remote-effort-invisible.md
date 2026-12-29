# 0034: the effort of remote workers is invisible and unset
<!-- Index: RCA 0034: remote workers ignore ROUTE_EFFORT and show no effort (#4011) -->

Found: 2026-12-29, card #4011 (part of #1728). Fix: this card.

## Symptom
The app shows an effort level next to each local worker (NAME.effort, #2796) but none for the remote workers claude5 and claude6. Their runs also start with the model default, not the ROUTE_EFFORT level (decision 0101), so they may spend more tokens than a local run of the same card.

## Cause chain
1. `worker-launch` ran `claude -p` with no `--effort`: the level never reached the remote.
2. `worker-ctl start` took only USER and CARD, so the router had no way to pass it.
3. `save_remote_status` kept name, time and text only: no NAME.effort in remote-status/.
4. Why nothing caught it: #2796 added the file for local runs only, and no test compared a remote command line with a local one.

## Fix
`start USER CARD [EFFORT]` (allowlist in worker-ctl, refused otherwise); worker-launch passes `--effort`, writes NAME.effort and returns it in `status`; the router writes remote-status/NAME.effort. A test fails if worker-ctl and route-start lists differ.
