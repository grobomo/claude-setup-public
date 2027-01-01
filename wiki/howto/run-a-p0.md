# Run a P0 (manager guide, P0 v2)
<!-- Index: Run a P0 (manager guide) || grace, stop, split, standby, end; what the manager does (#570) -->

What P0 does, what the manager does, and how to end it (#570, part of #544 and #450). The user's side (tap P0 in the todo app) is in [use-p0-all-hands.md](use-p0-all-hands.md). Design and reasons: [plans/p0-all-hands.md](../plans/p0-all-hands.md), section "P0 v2".

Status (2026-12-15): this page describes P0 v2. Auto-split (#556) and the grace notice (#554) are live. Stop-after-grace and standby arrive with #555; until it merges, a worker past grace is stopped by hand. The release step is gone from the guide and the router.

## What P0 does

1. **Pending.** The user picks card N. Until N or an open `p0-of-N` card is startable (no `manager` or `blocked` label), nothing stops (#467) and the manager gets an urgent `p0` item to plan it.
2. **Grace notice.** Each worker on another card gets one notice: commit and push your WIP, no PR, end your turn. It has about 1 minute (plus up to one router tick).
3. **Stop.** After the grace the router stops the worker. Its card goes back to Queued and resumes later from its saved branch. No failure is counted.
4. **Split.** The router auto-splits N into `p0-of-N` sub-cards (label `p0-of-N`, title "... (part of #N)"), at most one per worker, at most 3 splits per P0. Off switch: `ROUTE_P0_SPLIT=off`. Card N gets one note per sub-card event, each posted once: created, closed, needs you (decision 0262). Close and needs-you come only from the clock job `tools/post-p0-card-events`; the router posts worker-flag notes (decision 0267).
5. **Standby.** Workers get only N and `p0-of-N` cards. A worker with nothing to do shows `p0-standby` in the app and heartbeat. Its start order (decision 0261): a startable P0 card first; then a spare `assign-of-N` card while the assigned worker is busy, keeping `ASSIGN_OVERFLOW_KEEP` (1) Queued (#3747); then, while the P0 Verify backlog is not empty, one peer-verify run of a `p0-of-N` Verify card it did not build (#4637, see [watch-verify.md](watch-verify.md)); then nothing: it waits in `p0-standby`. No borrowing and no non-P0 fix run under a P0 (decision 0314, #4453; decisions 0254, 0265, 0291 are superseded). More than 15 min in standby raises the P0-STANDBY alarm naming the cause and the Verify backlog ("; Verify backlog N", #4637); the fix is more startable P0 cards, not a borrowed card.
6. **End.** N gets Priority P1 (the manager moves it to Verify), `STATE/P0` is removed, normal routing resumes on the next tick.

## What the manager does

The `p0` secretary item prints the same steps (P0_GUIDE in `tools/secretary`).

- Keep your session; P0 never stops the manager.
- Plan N at once: small card -> make sure N has no `manager` or `blocked` label; big card -> split it, or let the router split it and add sub-issues it missed.
- Drop all other work: reply to the user, review and merge P0 PRs, improve the P0 automation.
- A worker FLAG whose work is already met: `tools/answer-flag N --done "WHY\nEvidence: ..." --test FILE` closes the card to Verify; plain `answer-flag N TEXT` sends it back to a worker (#2179, see answer-worker-flag.md).
- Do not release workers (`STATE/P0-release` is the old v1 way).

## End it

Best: the user taps "P0: #N", then **End P0** in the app. It sets Priority P1 and removes `STATE/P0`; it does not move the card (move N to Verify yourself, step 1 below).

By hand, when all sub-PRs are merged and tested:

1. `tools/board move N Verify`
2. `rm -rf ~/.local/state/claude-setup/P0`
3. `tools/set-issue-priority OWNER/NAME#N P1 --force` (`--force` overwrites the P0).

Never leave `STATE/P0` behind: the router would keep every worker on N.

Check it worked: the app header button no longer shows "#N", and within a router tick workers pick up normal Queued cards.

Note (#1490): the `worker-ok` label is a no-op (decision 0087); it may stay on old cards.
