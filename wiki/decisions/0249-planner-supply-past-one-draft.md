<!-- Index: 0249 Planner supply past one draft: P0 standby route on #1728 (#3536) -->
# 0249: how planner card supply scales past one draft at a time (#3536)

Topics: workers
Status: accepted, 2026-12-27 (card #3536, planner draft dl-2777dc9e, part of #1728). Supersedes the first sentence of 0243 line 18 only (the ban on parallel drafts as a way to scale supply); the chain of 0243 stays.

## Context
0243 line 18 says: "Two parallel drafts cannot see each other's items, so they would repeat steps and double the Opus cost every tick, starved or not. A chain runs only after a real post, and the second draft sees the first one's step keys. Cost: a tick that posts may run up to about 35 min."
Chain alone is still one draft at a time. Under a P0 (all workers wanting cards) one draft per about 10 min is too slow.

## Options
Figures are estimates from 0243 and 0246 (draft = one Opus run, about 10 min), not measurements.
Measured today: one draft posts 2 to 6 cards (planner-ticks.jsonl rows: 2, 4, 6, 5 items; average about 4). So today costs about 0.25 draft per card.
- a: a NEW route "p0-step" on #1728 (none exists: the router has 0 matches; the nearest existing standby route is the split run, tools/route-cards-to-workers:116). An idle standby worker gets it. The router picks the step, not the worker: in one tick, under its lock, it gives each standby worker a different uncovered Plan step. That is what backs "repeated step keys: none". Opus cost per card: about 1 draft per card, so about 4 times today (0.25) per card. Minutes to first startable card: about 10 (draft) plus routing.
- b: parallel drafts on disjoint feed parts, with a shared claimed-step-key file written before each draft starts. Repeated keys: none only if the claim is atomic; a crash after claim leaves a key never filed. Each draft still posts about 4 cards, so about 0.25 draft per card (same as today), plus a wasted run whenever a draft finds nothing new. First card: about 10, in parallel.
- c: bigger items of 30-60 min. Repeated keys: fewer (fewer items). Cost per card: lowest (one draft feeds a worker 3-6 times longer). First card: slower to finish, and a bigger item is a bigger review and a bigger failure.

Per card: a about 1 draft, b about 0.25 plus waste, c below 0.25. On cost alone a loses to b and c.

## Choice
Option a, knowing it costs about 4 times more Opus per card than today. Why it still wins: it applies only under a P0 (all workers wanting cards), where idle workers cost more than extra drafts; it adds one new route but no shared state to corrupt (the router hands out steps under its own lock); and the planner still sees every step key. Cap: p0-step runs only while a P0 is pending. b stays the fallback if a is too costly or too slow; measure drafts per card after the first P0 and switch if it is above 1.5. c is not chosen: it changes card size (a review cost), not supply.

## Fixture test (to build in the next card)
tests/test_planner_supply_no_repeat_step_key.sh: a fixture Plan with 6 steps and 3 simulated standby workers each calling the p0-step route; assert the 3 results are 3 different step keys and, after 2 rounds, no key appears twice in planner-ticks.jsonl.

## Why
Community and docs evidence (opinion, not official docs for this project):
- Atomic claim before side effects is the usual cure for duplicate work between parallel workers, with a lease so a crashed worker does not hold a key forever (b needs both): https://dzone.com/articles/Single-Run-Idempotent-Job-Queue
- Stack Exchange: the shell-locking Q&A https://unix.stackexchange.com/questions/22044/correct-locking-in-shell-scripts (checked via the API: title "Correct locking in shell scripts?", score 77; its top 3 answers name mkdir, and the second also names flock and atomic) is the source that a claim file needs an atomic create (mkdir or flock), which is the extra part b has and a avoids.
- Reddit (r/devops, via broker, #3032; weak evidence: scores 0-5, few comments, some commenters disclosed product ties; none answers the claim-key vs dispatcher question directly; no permalink was kept, because the quarantined summary carries none, and delegate dl-a0b4250e asks for code-added permalinks):
  - Keep job state, dedupe keys and retries in-house; only outsource the fetch layer. Fits a: the shared Plan stays the one source of step keys.
  - In a CI-runner thread, duplicate runs across sessions were the biggest waste, and one-at-a-time was chosen because changes overlap files; no commenter gave a safe overlap method. Fits a over b.
  - Parallelism has a saturation point to find by measurement (2 to 6 runs halved suite time; 8 broke a timing test). Supports starting with a and measuring before b.

## Undo
Revert the PR.
