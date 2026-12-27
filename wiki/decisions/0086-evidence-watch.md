# 0086: Evidence watch for conditions the user cannot catch by hand (#825)
<!-- Index: 0086: evidence watch for conditions the user cannot catch by hand (#825) || superseded by 0239 -->

Status: superseded by 0239 2026-12-27 (manager, follows #3402: Verify evidence is now judged by the claim gate, tools/answer-flag:52); was proposed.

## Context
Some Verify tests need a rare condition (server busy, RAM high, a worker paused). The user cannot be asked to catch it. #797 needs "load above the limit: claude5 still starts, local shows local busy".

## Options
1. Ask the user to watch and tap. Fails: the condition is gone by the time they look.
2. A router step that checks watches inside the router tick. Couples a verification aid to the router and its gh budget.
3. A separate tool plus a user timer (every minute) that reads only local files, captures evidence once, and posts one comment through the secretary.

## Choice
Option 3: `tools/watch-verify` with `modules/comms-app/watch-verify.timer`.

## Why
- No gh calls in the check, so every minute is cheap: one /proc read, one log tail.
- The condition set is small and fixed (`load>X`, `ram>X%`, `worker-paused NAME`, `router-reason TEXT`, and `run-ok RUN_ID`, the only one that calls gh, at most once per 5 minutes): no user-supplied code runs. An optional `--check CMD` runs one fixed tool from `tools/` once on a match (no shell; other paths refused).
- Log-based conditions only count lines newer than the watch, so old events never fire it.
- The state is saved as "fired" before the comment is sent; a failed post retries the saved evidence, so evidence is captured once.
- The screenshot reuses `tools/snap-live-app --force --no-cards` (#647); no second browser path.
- The manager still judges pass or fail; the watch only collects facts.

## Undo
`systemctl --user disable --now watch-verify.timer`; delete the units and the tool.

## Limits
The screenshot is the whole app page, not only the workers list. "Worker paused" is read from the router journal line written when a worker hits its usage limit (#797 follow-ups can add more conditions).
