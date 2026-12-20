# Plan: workers do all the work (#275)
<!-- Index: Workers do all the work (#275) || reviewed, building -->

Status: building: step 9 left (5c install unchecked). Built: 1 identity (#276), 2 CODEOWNERS, 3 self-merge-pr, 4 retire ship and deploy-main timer, 5 gsu per worker code (v13, #292), 6a/6b deny list as hint, 7 changelog repo (#294), 8 direct talk (#295). Reviewed 2026-12-13 (fresh subagent: 5 must, 4 should, all folded in). Decision: [0052](../decisions/0052-workers-have-full-control.md). Builds on [worker-autonomy.md](worker-autonomy.md) (0050) and [more-workers.md](more-workers.md).

## Goal

The user, #275 (2026-12-13):

- "You need to outsource ALL your work to other Claude workers. Claude2 3 and 4 will do YOUR old work. Your NEW work is making sure they all do your old work as good as you did. All the same rights that you have, including gsu runs and CI pipelines".
- "workers get their own gsu runs".
- "You should not be in the worker pipeline at all, you are on the side watching work after it happens ... New claudes get that exact same experience, full control. You just watch and correct procedures and restore damages after failures".

So each worker works the way the manager worked last week: it takes a card, plans, builds, tests, ships, runs its own gsu plans, logs server changes, and talks to the user on the issue. The manager (L4) is not a step anywhere in that flow.

## Where the manager is still in the pipeline today

- G1 merge: workers open PRs; L4 reviews and merges, so every card waits on L4.
- G2 deploy: L4 applies merged PRs to the live tree by hand (`gh pr diff` + `git apply`), so nothing goes live until L4 acts.
- G3 gsu: gsu reads one user's plan (`USER=` in its config, one sudoers file), so workers cannot write a plan the user sees.
- G4 deny list: tools/worker_card.py refuses cards that mention sudo, secrets, publishing or /etc, so those stay with L4.
- G5 changelog: the server changelog is in L4's private wiki, and workers cannot write there.
- G6 user talk: worker questions reach L4 as FLAGs; the user cannot answer a worker directly.
- G7 identity: worker comments post as `[claude]`, so the user cannot tell who did what (#276).

## Protected paths (review finding 3, 4)

A worker that can self-merge and auto-deploy could change its own guards. So these paths are protected. A PR that touches them is never self-merged: it needs the manager's OK (decision 0068; CODEOWNERS plus branch protection), and its PR body says so in its first line.

- modules/claude/gsu-run/** (gsu itself), any sudoers or install path that root runs
- tools/worker_card.py, tools/review-worker-pr, tools/route-*, tools/grade-worker-pr
- modules/claude/continuous-work/block-sudo-probes.py and the stop rules
- .github/** (CI and branch rules), CODEOWNERS, this list

## Steps

Each step is one worker card (label worker-ok) with one command whose output proves it, except step 0. The current path keeps working until its replacement is tested.

0. (L4, now) This plan, decision 0052, the fresh review (done, findings folded in), and the cards.
1. G7, identity (#276, queued P1): each worker posts as `[L3 claudeN]`; the app and the secretary know every tag.
2. Protected paths: CODEOWNERS plus a branch rule, and a test that a PR touching a protected path is not self-merged. Must land before step 3.
3. G1, self-merge: a worker merges its own PR when CI is green, the PR touches no protected path, and its self-review (tools/review-worker-pr on its own diff) has no blocking findings. L4 grades every merged PR afterwards (tools/grade-worker-pr) and writes a worker-notes entry for each problem.
4. G2, deploy, split into three cards:
   - 4a. Retire tools/ship: L4 also ships through PRs. tools/ship compares blob hashes and pushes with push-folder-to-github.py from a non-git folder, so it must go before 4b.
   - 4b. Clone swap: clone main to ~/claude-setup-live, run the tests and health checks there, pause the timers (claude-wake, secretary, github-review run from %h/claude-setup), swap the folders, resume. Keep the old tree as a rollback. Untracked state (anything not in the public repo) is listed and moved first.
   - 4c. Deploy timer (as claude): `git pull --ff-only`, user-level steps only (user units, health checks). If a check fails, roll back the git tree to the previous commit and raise an alarm. A merged change to a root-installed file is not applied: the timer opens a "needs gsu plan" card instead.
5. G3, gsu per worker, split into three cards:
   - 5a. Design: per-user plan path, per-user sudoers file, one lock so only one window is open at a time, an audit (planned.txt) per run, and `gsu` lists the accounts with a pending plan, `gsu claude3` runs one. Today's tool reads one owner (PLANUSER/USER, claude-sudo-window.sh:107-112) and one sudoers file (:71).
   - 5b. The code and tests, including: a worker's window never grants another account.
   - 5c. Install: a gsu plan the user taps (protected path, so the user also reviews the PR).
6. G4, deny list: the deny check stops refusing worker cards. It becomes a routing hint: prefer a worker that passed the exam, and grade that PR first. The real guards stay: the gsu yes, and protected paths.
   - 6a, built 2026-12-13 (#290): `worker_card.refusal()` keeps only the author check; `worker_card.hint()` returns the sensitive word. route-start no longer refuses on it and writes `routes/CARD.hint` ("sensitive: WORD") so that PR is graded first. L2 dispatch (#1058) no longer refuses on the word either: it passes the word to the model as a fact, and the prompt says no only when the work needs root, /etc, secrets, tokens or publishing. Tests: `tests/test_worker_card.sh` R1-R3, H1; `tests/test_route_adapters.sh` S25-S26c.
   - 6b, built 2026-12-14 (#408): `route-start --hint CARD` prints the sensitive word (no file). The router asks it only for a worker WITHOUT an exam pass (last `results.tsv` row for that worker, column 3 = worker, column 4 = `pass=yes`); a hinted card, or one whose lookup fails, waits for a pass worker. `check()` reviews rows with a `routes/CARD.hint` file first; worker-alarm lists those cards first with `[sensitive: grade first]`. Tests: `tests/test_route_cards_to_workers.sh` HX1-HX9, `tests/test_worker_alarm.sh` S1-S3. Was: the router prefers a worker with an exam pass (`results.tsv`, column 3) for a hinted card, and the review step and worker-alarm list hinted PRs first. Today every worker in ROUTE_WORKERS passed the exam gate (more-workers.md step 5), so 6a alone loses no guard.
7. G5, changelog: leave the private wiki alone (it holds token and VPN notes). A new private repo holds only the server changelog, one file per row (no conflicts). Each worker pushes there with its own fine-grained token, scoped to that repo only, kept in its own ~/.config (mode 600, checked by tools/check-file-modes).
8. G6, direct talk: a worker asks the user on the issue with an ask marker. The secretary routes the answer to the worker the router assigned to that card (the router's card-to-worker map, never a tag in the comment text). Test: a spoofed tag does not reroute it. FLAGs stay for "stuck, need L4".
9. Acceptance and switch: one card runs Queued -> live, including a gsu run, with no L4 step. Then the router stops giving cards to L4. Kill-switch: `ROUTE_L4=1` in board.env puts L4 back on cards if the workers fail.

## Phases (each one worker-ok card, in this order)

1. Identity (built: #276).
2. Protected paths, CODEOWNERS (built: #275).
3. Self-merge (built: #275).
4. Retire tools/ship and the deploy-main timer (built: #275).
5. gsu per worker, code and tests (built: #292).
6. Deny list as a routing hint (built: #290, #408).
7. Changelog repo (built: #294).
8. Direct talk (built: #295, #1256): a worker asks the user on its card with an ask marker; the secretary routes the answer by the router's card-to-worker map, never by a tag in the comment text. Test: a spoofed tag does not reroute it (`tests/test_secretary.sh` W1-W2).

Not in this list (the user or gsu): 5c, the gsu install plan the user taps, and step 9 (acceptance and the switch), which needs a gsu run.

## Stays with L4 (review finding 6)

No worker equivalent yet, so these keep running as claude and L4 owns them: the secretary, github-review, QA watch, claude-work and claude-wake timers, health checks, backups (private wiki), tools/stop-all-claude, adding accounts claude5+ (more-workers.md). Each one can move to a worker card later, one at a time, only where it is safe.

## What L4 does after this

- Every wake: worker-alarm (idle, stuck, flags), the router heartbeat, and free memory.
- Grade each merged PR; on a problem, fix it or open a fix card, and add a worker-notes entry.
- Read each gsu audit; on an unplanned change, restore it and add a worker-notes entry.
- Improve procedures (prompts, tools, tests) through PRs, like any worker.
- Ask the user only for what a worker could not settle.

## Risks and guards

- A bad merge breaks the live tree: step 4c has health checks plus rollback of the git tree, and every merge needs green CI.
- A worker changes its own guards: protected paths (step 2) need the manager's OK (decision 0068).
- Two workers edit the same files: rebase before merge; conflicts on append-only files go away with #278 (one file per lesson).
- A worker gsu plan does harm: the user reads and approves every plan (unchanged), the audit compares what ran with the plan, and L4 reads every audit.
- Secrets: each worker gets its own scoped tokens in its own ~/.config (mode 600); nothing is shared with L4's. The private wiki stays L4-only.
- Memory: the router keeps its 600 MB free-memory guard (#262).

## Tests (per step, in each card)

- Self-merge: a red CI -> no merge; a blocking self-review finding -> no merge; green -> merged and graded.
- Deploy: a broken health check -> rolled back to the previous commit, alarm raised.
- gsu: two pending plans -> the user picks one; a worker's plan never opens a window for another user; the audit names the worker.
- Mutation tests for each guard, as today.

## Done when

A card goes from Queued to live on the server, including a gsu run, without L4 touching it. The user sees who did it, and L4's only trace is the post-merge grade.
