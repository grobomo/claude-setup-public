# Manager session jobs: who takes over each (#1830)
<!-- Index: Manager session jobs and owners || step 5b of the Phase 6 plan (#1830): every job has an owner role or a pain-case route and a test -->
Topics: workers

Part of #1728. Source: wiki/plans/rebuild-phase-6.md step 5b and manager step 5; roles from wiki/plans/rebuild-master-plan.md section 6.5; hooks from `modules/claude/continuous-work/`. Status: draft until the manager confirms it on #1728. Stopping the manager session (manager step 5) is blocked until then.

## How to read it

Owner = the role that does the job once the session is gone. Route = what happens when no role can (pain case: the responder raises it, and a person-only item reaches the user through the approval queue). Test = what already proves it, or `GAP` with the card that must add it before the session stops.

## The table

1. Review worker PRs (tier S OK review)
   - Owner: reviewer role; verdict in the hub, merger reads it
   - Test: scenario `shadow-review`
2. Review non-worker PRs (a PR by the user, a role or the manager)
   - Owner: reviewer role, same path; a PR the reviewer cannot judge becomes a pain case and goes to the user as an approval
   - Test: GAP: scenario `review-non-worker`
3. Merge (hand-merge, `approve-pr`)
   - Owner: merger (plain code); `BREAK_GLASS=1` until step 9
   - Test: `tests/test_approve_pr.sh`
4. Decisions and decision records
   - Owner: planner writes the record; a choice only the user can make is a pain case with a card
   - Test: `tests/test_accept_merged_decisions.sh` (records); GAP: decision routing
5. File cards (follow-ups, role cards, reminders)
   - Owner: planner (cards from plans); reporter (standing and reminder cards); secretary (from replies)
   - Test: `tests/test_refill_backlog_from_plans.sh`, `tests/test_manager_reminders.sh`
6. The #1728 Plan comments (auto-split of a "Plan:" comment)
   - Owner: planner role
   - Test: scenario `shadow-builds` (planner match by title)
7. Reply to the user (secretary queue)
   - Owner: secretary role
   - Test: scenario `shadow-replies`
8. User-approval queue (gsu runs, deploy taps, secrets)
   - Owner: stays with the user by design; the approval queue asks, the secretary relays
   - Test: `tests/test_approval_queue.sh`, `tests/test_approval_queue_ask.sh`
9. Sudo plans (write the exact commands first, audit after)
   - Owner: planner writes the plan with `tools/write-gsu-install-plan`; the user approves; a plan nobody can write is a pain case
   - Test: `tests/test_write_gsu_install_plan.sh`
10. Freeze list (hold cards that touch a rebuilt part; freeze merges)
   - Owner: planner keeps the list on #1728; `freeze-merges` runbook for merges
   - Test: `tests/pain/test_runbooks.py`; GAP: list owner
11. Keep workers busy, triage Queued cards, `worker-ok`
   - Owner: dispatcher (plain code) and builder slots
   - Test: scenario `shadow-builds`
12. Read worker FLAGs and answer them
   - Owner: pain responder raises it; planner or user answers by kind
   - Test: `tests/pain/test_responder.py`
13. CI failures and repairs
   - Owner: repair role and the CI role agent
   - Test: scenarios `repair-fail`, `repair-timeout`
14. Watch the fleet, restart parts, alarms
   - Owner: watchdog and deadman (Phase 2)
   - Test: scenarios `watchdog-two-fails`, `vps-stopped`
15. Task line, wake and idle flags, Stop-hook loop
   - Owner: retired (step 7a); the runner knows what runs
   - Test: step 7a tests, scenario `no-long-claude`
16. Protect merges (hooks `guard-manager-ok`, `guard-protected-merge`, `deny-pipeline-actions`)
   - Owner: stay as role-policy rows in the hook dispatcher
   - Test: `tests/hooks`
17. Lessons, wiki notes, RCAs, weekly process note
   - Owner: planner and reporter
   - Test: GAP: scenario `reporter-weekly`
18. Start a session by hand (break-glass)
   - Owner: operator policy (master 6.13), logged
   - Test: scenario `manual-session`

## Gaps (a card each, before manager step 5)

Rows 2, 4, 10 and 17 name a GAP. None blocks the write-up; each blocks the stop. The manager files one card per gap when confirming. Until a gap card is merged, its job stays a pain case routed to the user, so no job is dropped silently.

## Check

Every row has an owner or route; `grep -c '^[0-9]*\. ' wiki/howto/manager-jobs-owners.md` gives 18. Tests named here exist unless marked GAP.
