# Plan: see and reduce Claude usage (#72)
<!-- Index: Claude usage: see it, reduce it || #72 -->

Status: building: step 2 built (#1087, switch ASLEEP_ENABLED=1 in claude-wake.env, not yet on) and step 3 (lower effort for routine work) left; step 1 done 2026-12-08, 120k compact window done (decision 0036). Accepted by the user on #72.

## Goal (user, #72)
"Is there any way to monitor claude usage and try to reduce it? Maybe
reduce effort unless needed? Or find ways to pause without using api
for longer periods between tasks ... how can we compare usage rates
before and after change? Can we track stats in a graph?"

## Facts (code.claude.com/docs: statusline, costs, hooks)
- Status line input has rate_limits.five_hour / seven_day
  (used_percentage, resets_at); subscribers only.
- The session is re-read on every reply (cache reads): 240-300M
  tokens/day on 12-06/07 (wiki/usage.md). Biggest cost driver.
- A hook's `if` filter runs the hook anyway when it cannot split a
  command (heredocs): our Haiku privacy review ran on many commands.
- effortLevel in user settings is ignored for this model; /effort
  works per session.

## Steps
1. DONE 2026-12-08: status line + usage page + alerts
   (modules/claude/usage); privacy hook early exit.
2. PART DONE 2026-12-08: no Monitor watch (its 30-min expiry woke me
   each time); claude-wake.timer (no AI) already wakes an idle Claude.
   Still to try: idle = asleep: when every card waits on the user, end the session;
   a no-AI timer checks GitHub and starts a fresh Claude (handoff
   file) only when the user writes. Compare on wiki/usage.md.
   Built #1087: wake-idle-claude.sh ends a session idle over
   ASLEEP_AFTER_MIN (30) with nothing waiting (sends /exit once, writes
   STATE_DIR/asleep); start-claude-work.sh skips while asleep; a user item,
   a review wait or the Wake button removes it, writes handoff.md and starts
   a fresh Claude. Off unless ASLEEP_ENABLED=1.
3. Lower effort for routine work (per-session /effort; check how an
   unattended start can set it).
   BUILT 2026-12-17 (#1089), switched on by default in #1104
   (decision 0101; built: #1104): `ROUTE_EFFORT` in
   claude-wake.env makes tools/route-start start worker runs with
   `claude -p --effort low` (code.claude.com/docs/en/cli-reference).
   Unset = low (#1104); `ROUTE_EFFORT=off` or empty = no flag = the model default (medium on Opus 5.5,
   code.claude.com/docs/en/model-config). Manager session unchanged
   (not routine). Remote workers (worker-launch) not yet: sudo drops
   the env, so it needs its own setting (later card).
   To compare: note worker read/reply and replies/day in the private
   usage.md before the first run with this change, then 1-2 days
   after; `ROUTE_EFFORT=off` restores the old behaviour.

## Experiment: smaller context (user, #72, 2026-12-08)
Fact: read per reply = context size, avg 160-195k/day (wiki/usage.md).
Knob: CLAUDE_CODE_AUTO_COMPACT_WINDOW (token count, >= 100000;
code.claude.com/docs/en/env-vars). Costs page: "/compact reads the
conversation it summarizes", so compacting often is not free.
1. Add "read per reply" to wiki/usage.md (the metric to compare).
2. Window 120k for sessions started by start-claude-work.sh; run
   1-2 days; compare read/reply and replies/day; watch quality (redo
   rate, lost context in handoffs).
3. Haiku subagents for bulk reading (logs, docs): their reads still
   count, but on a cheaper model, and only the summary enters my
   context. Try on web/doc reads first.

## Phases
Step 1 is built (2026-12-08). Left, in order:
1. Step 2, idle = asleep (built: #1087): when every card waits on the user, end the session; a no-AI timer checks GitHub and starts a fresh Claude (with a handoff file) only when the user writes. Compare usage on wiki/usage.md. Test: fake "all cards waiting" ends the session once; a user comment starts one.
2. Step 3, lower effort for routine work: check in the docs how an unattended start can set the effort per session (effortLevel in settings is ignored for this model), then set it for routine cards. Test: the start command carries the setting; a note in wiki/usage.md compares before and after.

Phase 2 (step 3) built: #1104.
