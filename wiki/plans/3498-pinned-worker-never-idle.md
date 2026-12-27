# Plan: a pinned worker is never idle, and every fix gets a follow-up check (#3498)
<!-- Index: Pinned worker never idle, fix follow-ups, ETA gate (#3498) || proposed -->

Status: proposed 2026-12-27 (#3498, from #1199).

Ask (the user, #1199, 2026-12-27): "make a new issue for pinning Claude 6 to work on this one. Dont let me come back to Claude 6 not working on this again in the future". Earlier on #1199: "Make a better plan to fix Claude 6 and a better process for your fixes in general that involve some actual follow up not just guessing".

## What went wrong (facts, 2026-12-27)

- claude6 was 7% busy over 3 h; its top cause was `pinned/pinned to #1199` for 149 min (worker-alarm busy cache at 08:42 CST, from `tools/measure-worker-busy --causes`).
- The router lets a pinned worker start only pin cards: "pinned: only its card, P0 or not" (`tools/route-cards-to-workers:4564`). Decision 0236 accepted the cost: "A pinned worker sits idle while N waits on review" (`wiki/decisions/0236-pin-one-worker-to-one-card.md:25`).
- During the P0, the fix run for claude6's own pin card PR was held ("PR needs a fix; held until P0 #1728 ends"). PR 3113 (#3490) fixed that: `p0_held` now lets the pin card of the worker that holds it through (`tools/route-cards-to-workers:3007`).
- The planner asks for only one item per pinned card that has no startable pin card (`modules/runner/start-planner-run:154`, `missing_pins`). When the split refuses that one item as a twin (item 7555: dl-e0162280 vs #3492), no card is made and the worker waits for the next planner run.
- No alarm fired. LOW-BUSY needs worker-ok cards "Queued the whole window" of 3 h (`tools/worker-alarm:33`); the window start (`since`) is cleared in `stamp_queue` when the queue empties (`tools/worker-alarm:755`) and read in `busy_rows` (`:790`), and on 2026-12-27 it was 06:47, so LOW-BUSY could not fire before 09:47. No alarm line covers a pinned worker with no card.
- I posted ETAs for claude6 that were guesses: no merged fix, no computed time, no check booked to prove them.

## Community and prior art (rule 7)

Community opinion (r/sre, not official docs), from 3 threads, about 75 comments: teams track items with an owner and a due date and send automatic, escalating reminders (Slack bots, age reports). One comment: "the issue is rarely the tool but rather the discipline and management." Nobody described checking a fix again after it ships.
- https://reddit.com/r/sre/comments/1nzxpz4/weve_written_23_postmortems_this_year_and/
- https://reddit.com/r/sre/comments/1m6y5y0/after_an_incident_is_resolved_how_do_you_handle/

Vendor and practitioner pages go further than the threads. OneUptime: "A merged pull request proves that code changed. It does not prove that the postmortem action controls the failure". Rootly gives each item a verification note that says how you will know the fix worked. Google's SRE workbook gives action items owners and due dates.
- https://oneuptime.com/blog/post/2026-07-31-verify-postmortem-actions/view
- https://rootly.com/incident-postmortems/action-items
- https://sre.google/workbook/postmortem-culture/

Idle alarms: Temporal's worker alerting docs say a "no completions" alarm false-fires on an idle queue, so pair it with a demand signal. Here the demand signal is the pinned card itself: it is open, so work exists.
- https://docs.temporal.io/best-practices/worker-alerting

GitHub search (web engine): no existing tool for "pinned worker starved" alarms; ecs-watchbot (queue-depth alarm) and Temporal's alerts are patterns only. So we extend our own `tools/worker-alarm` and router instead of adopting a tool.

## Design

Order for a pinned worker on each router tick: (1) a startable pin-of-N card; (2) else a pin-step run on N (Part C); (3) else borrow other cards (Part C2). The pin is never dropped; only the start rule changes. The stopped, host, usage cap, exam and login states keep their current rules: they `continue` before the pinned check (`tools/route-cards-to-workers:4862-4896`), so their ticks never say `pinned`.

### Part A: PIN-IDLE alarm (detect)

Source: the router tick log `router-worker-ticks.jsonl`, one row per worker per tick with `state` and `why` (`log_ticks`, `tools/route-cards-to-workers:515`), which `tools/worker-alarm` already reads (`tick_log`, `tools/worker-alarm:557`). The router state `pinned` is set at `:4899` and `:4947`. Rows with another state (cap, exam, login) never count, so PIN-IDLE does not report the wrong cause.

`tools/worker-alarm` gets a line `PIN-IDLE w #N Mm`: every tick row of worker w for at least `ALARM_PIN_IDLE_MIN` (10) minutes says `pinned`, and card N is open. It is due in `check` mode, so it wakes the manager and the Stop hook holds on it. The text names the wait: "no startable pin-of-N card" or "pin card #M in review (PR P)". A pin PR in review is the manager's job, so this line also pulls my review forward.

LOW-BUSY (`tools/worker-alarm:33`) stops resetting its window on one empty tick: it fires when worker-ok cards were Queued in at least 90% of the tick rows of the 3 h window, read from the same tick log (`queued_ok`).

### Part B: pin card supply (prevent)

The planner keeps `PIN_SPARE` (2) startable pin-of-N cards per pinned card, not 1: `missing_pins` (`modules/runner/start-planner-run:154`) becomes "fewer than PIN_SPARE startable". When the split refuses a pin item as a twin of a card whose PR is merged, the planner revises it once with `--not-twin "#M: PR P merged; this is a follow-up"` (the fix item 7555 needed by hand). If the planner does not run, PIN-IDLE catches it in 10 min and Part C does not need the planner.

### Part C: pin-step run (fallback)

Trigger: worker w is PIN-IDLE for `PIN_STEP_AFTER_MIN` (10) min and no pin-of-N card is startable. The router starts a route of kind `pin-step` on card N with one job: read #N and its open pin-of-N cards and PRs, pick the next step that none of them covers and that edits none of their files (the router passes the file lists of the open pin PRs), do it, and open a PR titled "... (part of #N)". Two endings: a PR, or the line `PIN-STEP: all steps wait on the user or a review`.

P0 paths: `may()` (`:4560`), `p0_pass` (`:4519`) and `p0_held` (`:3007`) each get an explicit rule that a `pin-step` route of w on its own pin N counts as a pin route, so P0 neither blocks nor stops it.

Loop guard: a pin-step run that ends with neither a PR nor the line gets no new pin-step for `PIN_STEP_RETRY_MIN` (60); the worker goes to C2 meanwhile.

### Part C2: borrow (last resort)

After the `all steps wait` line or a failed loop guard, `may()` lets w start other cards by the normal rules (P0 cards only during a P0) until a pin-of-N card is startable. The borrow ends at the next tick on which a pin card is startable; w finishes the borrowed run first. The router posts "claude6 borrows: all #N steps wait on X" once per borrow on #N. A decision record replaces the cost line of 0236 ("A pinned worker sits idle while N waits on review", `wiki/decisions/0236-pin-one-worker-to-one-card.md:25`).

### Part D: follow-up record for every announced fix (prove)

`tools/follow-up add --card N --claim TEXT --check CMD --due ISO-UTC [--sha SHA]` writes a JSON record `fu-XXXXXXXX` (fields: id, card, claim, check, due, sha, state, posted) in the state dir, not a tracked file (lesson 1003). The format is fixed in phase 4, because phase 5 reads it. The wake tick (no new timer) runs each due check through `tools/keep-output`, then posts "met" or "missed" on card N through `tools/secretary say`, quoting the check and citing the kept output file. A missed check also makes one urgent secretary item and one planner feed line, so the planner (not the manager, decision 0233) drafts the P0 card. The feed line is sent once per record, so a check that cannot pass does not loop. `tools/follow-up list` shows open records; the session facts show the count due in the next hour. No existing tool does this: the follow-up mentions in `tools/board` and `tools/approval-queue` are about follow-up cards, not checks.

### Part E: ETA gate (no guesses)

Extend the claim gate (`tools/claim_gate.py`, `check` at `:161` and `require` at `:195`), which `tools/secretary say` already calls. A reply from the manager that has a time promise about a fix or a start ("ETA", "by HH:MM", "within N min", "should start", "will start") is refused unless it names a record `fu-XXXXXXXX` whose sha is on origin/main, has a deploy log line, and whose due time is at or after the next run of the timer that acts on it (from `systemctl --user list-timers`). The gate prints which of the three is missing. Router and service posters are exempt (`EXEMPT_POSTERS`, `:41`); break-glass (`:62`) works as for the other claim rules.

## Phases

1. Part A: PIN-IDLE line and LOW-BUSY share rule (`tools/worker-alarm`, tests). Smallest; makes the next idle visible within 10 min.
2. Part B: PIN_SPARE 2 and the merged-twin revise (`modules/runner/start-planner-run`, `tools/worker_card.py`, tests).
3. Part C: pin-step route, its P0 rules and the loop guard (`tools/route-cards-to-workers`, tests).
4. Part C2: borrow and its end, decision record that supersedes the 0236 cost line (`tools/route-cards-to-workers`, tests).
5. Part D: `tools/follow-up`, record format, wake tick hook (new tool, README, tests).
6. Part E: ETA gate in `tools/claim_gate.py` (reads the phase 5 record format; tests).

Phases 1, 2 and 5 touch different files and can run in parallel. Phase 3 waits on phase 1 (it reads the PIN-IDLE time). Phase 4 waits on phase 3 (same file). Phase 6 waits on phase 5.

## Tests (done when)

- A: a fixture tick log with claude6 `pinned` for 11 min gives a due `PIN-IDLE claude6 #1199 11m` line; 9 min gives none; one tick with a running pin route gives none; 11 min of `cap` gives none. LOW-BUSY fires for a 3 h window with one empty tick, and not with 20% empty. Mutants: the threshold, the state compare.
- B: with 1 startable pin card, `missing_pins` still lists N; with 2, it does not. A twin refusal of a merged card's follow-up is revised once; a second refusal is not. Mutant: PIN_SPARE 1.
- C: a PIN-IDLE worker with no startable pin card gets a pin-step route on N, also with P0 active (`p0_pass` keeps it, `p0_held` lets it through). The route prompt lists the files of an open pin PR. A run with no PR and no line gets no new pin-step for 60 min. Mutants: the P0 exemption, the retry wait.
- C2: after the `all steps wait` line, the worker starts a P0 card during a P0 and a normal card without one; a new startable pin card ends the borrow at the next tick; the borrow post is made once. Mutant: the borrow never ends.
- D: a due record with a passing check posts "met" with the kept path; a failing check posts "missed", makes one urgent item and one feed line; a second missed run makes no second feed line; a record not due is not run. Mutants: the due-time compare, the once-per-record cap.
- E: a reply with "ETA 10:30" and no record is refused; with a record whose sha is not on main it is refused naming the sha; with a full record it passes; a router poster passes; break-glass passes and is logged. A replay of the last 200 manager replies lists every refusal for a by-hand check of false refusals. Mutant: the time-promise regex.

## Follow-up for this plan

Each phase's PR gets a follow-up record once phase 4 exists. Until then I check by hand after each merge: the router log line for claude6 and the busy % at the next session facts. The first check is that the router gives claude6 the PR 3114 fix run now that PR 3113 has merged.
