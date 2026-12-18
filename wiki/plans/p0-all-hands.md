# P0 all-hands mode (#381, from #379)
<!-- Index: P0 all-hands mode (#381) || steps 1-5 built; supersedes Focus (#282) -->

Status: done 2026-12-16 (steps 1-5 and P0 v2 PRs A-D built: #382-#386, #457, #467, #554-#556; howto run-a-p0.md).

## Problem

**Focus (#282) is superseded by this plan.** The P0 button replaces the per-issue Focus button and `/api/focus` (see step 3). How to use P0: [howto](../howto/use-p0-all-hands.md).

Focus (#282) set a card to P0 and told the manager, but it never interrupted anyone (by design). On 2026-12-14 the user focused #370 while all 3 workers were on hour-long runs. Nothing visibly changed for about an hour (#379).

The user wants "all hands on deck": tap once, everyone drops their card and works on this one until it is done.

## Behaviour

1. **One P0 button** in the header, beside Stop all. It replaces the per-issue Focus button, which sits too close to Send.
2. Tap P0 and the app enters pick mode: "Tap the card to make P0" plus Cancel. Tapping a card darkens it for about 1 s and does not open it. The button then reads "P0: #N". Tapping it again offers "End P0" (confirm).
3. Server: `POST /api/p0 {num}` (and `{end:true}`) writes STATE/P0 atomically (tmp file + rename) as JSON: card, old priority, who, when. It sets Priority P0 (reuse `set_priority`, same pattern as `focus()`), and queues a secretary item of kind `p0` (prio 0, a LOCAL kind). Only one P0 at a time: a new pick replaces the old one, and the old card gets its stored old priority back (not always P1). The app reads STATE/P0 on load, so a server restart loses nothing.
4. Sub-issues are marked with the label `p0-of-N` (machine-readable; `tools/board cards-json` emits labels already, so the router sees it with no new field).
5. Router, while STATE/P0 exists (read once per tick):
   - The stop pass runs **before** the limits check, so it also runs when limits are high (stopping is cheap).
   - The P0 card itself: if worker-ok it is routed like any card (it sorts first by priority). A worker already on it is never stopped.
   - Each worker on any other card (not P0, not `p0-of-N`) and not released is stopped the #326 way: save-worker-wip, stop, free, and the card is moved back to Queued (`act("move", card, "Queued")`, which `free` does not do today).
   - It hands out no new card except the P0 card and `p0-of-N` cards. A worker with STATE/P0-release/NAME gets normal cards. (Superseded by P0 v2 step 4 below: no release, #555.)
   - Review/fix runs and the green-PR merge for P0 and `p0-of-N` PRs keep going.
   - Remote workers: not saved today ("remote: not saved"); accepted for now, they are stopped like the rest and their card goes back to Queued.
   - A worker mid-push: save-worker-wip does a plain push afterwards, so it is safe.
   - If P0 ends mid-tick, the next tick simply routes normally.
   - Stale check: if the P0 card and its sub-issues have had no update for 2 h, the router raises a FLAG on the P0 card (once).
6. Resuming: route-start checks for an existing `WORKER/CARD-*` branch on origin; if found, the prompt says "continue on branch X" instead of "branch from origin/main". Without this, a stopped card would restart from scratch.
7. Manager, on the p0 item:
   - Read the card. Split it into sub-issues (`tools/board add ...`, labels worker-ok + `p0-of-N`, priority P0).
   - The router gives them to the freed workers.
   - Coordinate: review and merge the sub-PRs; add more sub-issues as needed.
   - **Release** workers the card cannot use: write STATE/P0-release/NAME. The router then gives that worker normal cards. Small P0s (like #370) need one worker, not three. (Superseded by P0 v2 step 4 below: no release.)
   - Done: the card goes to Verify with Priority P1 (user, comms#379; not its stored old priority); STATE/P0 and all STATE/P0-release/* files are removed; normal routing resumes.
8. The status lines show "P0 #N" for everyone involved. The app shows a thin red bar "All hands: #N" while P0 mode is active.
9. Safety: STOP-ALL wins over P0. P0 never starts a run when limits are high (the existing check). A missing STATE/P0 means exactly today's behaviour.

## Steps (one PR each, worker-ok, in this order)

1. (built, #382) Router + route-start: STATE/P0 gate (behind a missing file = no change), the stop pass before the limits check, move-to-Queued on stop, `p0-of-N` filter, release files, stale FLAG, WIP-branch resume in route-start. Tests in `test_route_cards_to_workers.sh` with fake workers.
2. Server + secretary: `/api/p0`, STATE/P0 JSON with old priority, old-P0 swap, `p0` in `LOCAL_KINDS` and the prio-0 tuple of tools/secretary. Keep `/api/focus` for now. Tests.
3. App UI: P0 header button, pick mode, darken, label, red bar; remove the Focus button, then the `/api/focus` route and the `focus` kind in the same PR. Read wiki/ux-principles.md first. Screenshots at phone width.
4. (built, #385) Manager prompt + Stop hook: the p0 item tells the manager how to split, label, release and end. Stop hook: while P0 is set, only the P0 card and `p0-of-N` cards count as next work (needs the label from step 1).
5. (built, #386) Docs: README and howto; mark Focus (#282) superseded in its plan.

### Step 1 as built (#382)

- STATE/P0 is read with one rule: missing file = today's behaviour; a file that is not JSON with a `card` number is ignored with a warning (never stops everyone on garbage).
- A `p0-of-N` label counts only when N is the current P0 card, so a label left from an older P0 does not pull workers.
- Stale check needs an update time: `tools/board cards-json` now also emits `updated` (the project item's `updatedAt`). The check uses the newest of that over the P0 card and its sub-issues, and the `when` field of STATE/P0 (epoch or ISO). Limit: project item `updatedAt` may not move on a plain comment. One flag (kind `p0-stale`), once per P0 (marker file STATE/P0-stale).
- Resume looks up the branch with `gh api .../matching-refs/heads/WORKER/CARD-` (same worker only, first by name, plain names only); a failed lookup means a fresh start.

### Step 3 as built (#384)

- The P0 button sits after Stop all, not before: browser tests click the first `#stopbar button` as Stop all, and the right edge is the easier thumb reach for the non-destructive button.
- The red bar is inside the sticky title row (`h1`), so it stays on screen while scrolling; the title height is re-measured by a ResizeObserver so the links and search bar stick under it. The same bar shows the pick prompt and Cancel.
- To move P0 to another card: End, then pick again (the button only offers End while P0 is set). The server still replaces an old P0 if one is picked some other way.
- Split: the `focus` kind stays in tools/secretary for now (its #427 ack and tests, and any focus item still queued). Removing it is a small follow-up PR.
- Follow-up done (#457): `focus` removed from tools/secretary. The #427 ack now works on `p0` items (title `P0 OWNER/NAME#N: ...`; the app now writes the repo). A leftover focus item prints one WARNING line in `next`.

## Decided open points

- Workers drop their card at once; the WIP is saved and the next run resumes it (step 1).
- Only the user sets P0 (not a worker FLAG).

### Step 4 as built (#385)

- Manager prompt: `tools/secretary` prints `P0_GUIDE` under a `p0` item (not under "P0 #N ended"): split with `tools/board add ... --label worker-ok --label p0-of-N --label P0`, coordinate, release, finish.
- `tools/board` writes the label `p0-of-N` as a snapshot tag `{p0-of-N}` (the Stop hook reads only the snapshot).
- Stop hook: while STATE/P0 is JSON with an int `card`, the manager's Queued list keeps only card N and `{p0-of-N}` cards. A bad file means no filter. Sub-issues with worker-ok are still worker cards (they never block the manager).
- Done (#458): `tools/set-issue-priority REF P1 --force` overwrites an existing Priority (not when other field values exist: the mutation would wipe them). The guide step 5 names it.

### P0 pending (#467)

Found on 2026-12-14 (claude-work.log): #463 went P0 before it had worker-ok. Step 1 stopped every worker at once, but step 3 skips a card without worker-ok ("#463 P0 skipped: no worker-ok"), so all 3 workers sat idle about 6 min until the manager added the label.

As built:
- Router: "P0 pending" = card N is on the board and neither N nor an open `p0-of-N` card has worker-ok. Then no stop pass and no P0 filter: normal routing, one line "P0 #N waits for worker-ok" per tick. The stale check still runs. The tick worker-ok appears, P0 mode starts as before. A P0 card that is not on the board is not pending (unchanged).
- Why sub-issues count too (the card plan said only N): the guide's split path labels the `p0-of-N` cards, not N. Counting only N would keep a split P0 pending forever.
- Router writes STATE/P0-pending (`{card, key, queued}`) while pending and removes it otherwise. The first pending tick per P0 (card + when) queues one secretary `p0` item "P0 #N needs a plan + worker-ok" (prio 0, top of `next`, guide below it); a failed queue is retried next tick. Dry-run touches neither.
- Comms app: `GET api/p0` adds `pending` (true when STATE/P0-pending names the same card); the red bar then reads "All hands: #N (waiting for plan)".
- P0_GUIDE: new step 0 (stops start only with worker-ok) and the small-card path (worker-ok on N itself).

## P0 v2: grace, no release, auto-split (#544)

The user, on comms#544 (2026-12-15): give workers 1 min to save their work, then stop them and start fresh runs on the P0; the router splits the P0 into sub-tasks; workers stay on the P0 until it ends ("no going back to other cards while P0 is active"); the manager keeps its session (so it can fix a broken restart) but drops all other work and builds the P0 automation.

Today: the stop pass stops at once; a worker with no P0 part is released (STATE/P0-release/NAME) and gets normal cards; the manager splits by hand.

Reviewed 2026-12-15 (fresh Plan subagent): two blockers fixed below (workers cannot read claude's folders, `/home/claude` is 700; workers cannot write the board, `tools/board` uses claude's board.env).

1. **Grace notice (best effort).** Workers run `claude -p` (route-start), so the notice enters through a new worker PreToolUse hook that denies one tool call with the notice as the reason, once per notice. The router writes the notice into the worker's home with `tools/as-worker NAME ... sh -c 'cat >~/.local/state/claude-setup/p0-notice'` (as save-worker-wip does), JSON `{card, p0 key, text}`. Text: "P0 #N: commit and push your WIP (include new files), do NOT open a PR, then end your turn." Why it matters: save-worker-wip skips untracked files. Constant `P0_GRACE_S = 60` (`GRACE_S` is taken). Real wait is 60 s plus up to one router tick (about 2 min); a worker inside a long tool call sees the notice only when it ends. The router clears the notice in `free()`, before every launch, on P0 end or move (key = card + when), when the card gets `p0-of-N`, and on `--stop-all`. Remote workers: no grace, stopped at once (worker-ctl has no notice verb; remote WIP is already not saved).
2. **Stop after grace.** `check()` treats an ended run with a matching grace file as a P0 stop: card to Queued, no failure count, grace file removed. Otherwise the stop pass stops the worker on the first tick after the deadline.
3. **Fresh runs.** Unchanged: route-start starts a new session per card. P0 never stops the manager session.
4. **No release, standby.** While P0 is active (not pending): P0-release files are ignored (warning per tick); fix and wake runs start only for P0 and `p0-of-N` cards; the open-PR cap counts only P0 PRs. A worker with nothing to start gets a split run (step 5) or verdict `p0-standby`, which `starved()` ignores and the app and heartbeat show. Update every release mention: P0_GUIDE (tools/secretary), comms app, howto, this plan.
5. **Auto-split.** Never while P0 is pending. A split run has its own key (not card N's row or N.out), `route-start --split N`: no branch, no PR, no failure count. Prompt: read N, its open `p0-of-N` cards and any running branch/PR for N; propose up to (standby workers) sub-tasks that do not touch the same files, as a JSON block in the last message. The router (claude identity) creates the cards with `tools/board add Queued`, labels worker-ok + `p0-of-N`, title "... (part of #N)", body starting "Plan:". Limits: one split at a time, 3 per P0 key, open `p0-of-N` cards at most the worker count, duplicate titles dropped, same STOP-ALL/limits/room checks as starts, off switch `ROUTE_P0_SPLIT=off`.
6. **Manager guide.** P0_GUIDE: no release step; "drop all other work: reply to the user, review/merge P0 PRs, improve the P0 automation".

Built (#556, PR C): step 5 as written, with these choices: split runs live in their own `splits` table (not `routes`), local workers only (worker-ctl keys runs by card), idle = verdict `no-cards` (steps 2/4 not needed), and after a run ends no new split starts in the same tick (the card list is stale).

Built (#555, PR B): steps 2 and 4. The stop pass writes the notice and STATE/P0-grace/NAME `{card, started, until}` (until = now + P0_GRACE_S, env `ROUTE_P0_GRACE_S`); it stops the run on the first tick after `until`. `check()` treats a run that ends while its grace file matches (card + start time) as a P0 stop: Queued, no failure, no flag (also when the P0 ended meanwhile: the worker was told to stop). Stale grace files (run gone, PR opened) are swept each tick. Release files are ignored with a warning; fix/wake runs and the open-PR cap are P0-only while P0 is active (not pending); verdict `p0-standby` replaces `no-cards` during P0 (starved() ignores it; split runs pick standby workers); the app's idle line says "P0 standby" (fresh router heartbeat). The app still deletes old P0-release files at pick and end.

PRs (in order; A done in #554: `worker-p0-notice.py`, setup-worker-account installs and checks it, the router writes it on a P0 stop and clears it in `free()`, before a launch, on P0 end/move/pending, when the worker's card is on the P0, and on --stop-all; markers in STATE/P0-notice/WORKER; the write is inert until PR B adds the 60 s wait): A = worker hook + setup-worker-account install/check + router writes/clears notices (inert until notices exist; workers re-set up before B, may need a gsu step). B = steps 2 and 4. C = step 5. D = step 6 + howto.
