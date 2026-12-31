# RCA: the user-key card filer read the wrong board and blocked the pick (#4488)
<!-- Index: RCA: user-key card filer blind and blocking || fixed in #4488, part of #1728 -->

Found: 2026-12-31, planner draft dl-eca21350. Part of #1728. Follows RCA planner-user-key-overclaim (option D, #4447).

## Symptom
Read from the code (p0_step.py at main before #4488), not from a live run:
- The titles command was `gh issue list --state all --limit 1000 --json title` with no repo (line 336). gh takes the repo from the working directory, so from a worker clone it read the public repo, not the board.
- `pick` called file_user_cards (line 487) after printing the keys; route-start waits for pick with timeout=20 (route-start:1090) while one `board add` may take 120 s (line 405) and the titles read 60 s. A slow board held the split run's keys back until the 20 s timeout killed pick, and then the keys were lost for that run (fail open: []).
Check: a pick against a fake board that sleeps 30 s took 30 s before the fix and under 1 s after (tests/runner/test_p0_step_user_key_card.py).

## 5 whys
1. Why could a key be carded twice, or a card be missed? The dedupe read titles of the wrong repo, so a key already carded on the board looked cardless (or the reverse).
2. Why the wrong repo? The command named no repo; the tests faked it with P0_STEP_TITLES_CMD, so the default was never run.
3. Why did a slow board hurt the keys? The filing ran inside pick, on the path that hands keys to a worker.
4. Why was it put there? #4447 wanted "after the claims lock is released" and pick was the only place that already had the lock and feed paths.
5. Why no test? The test checked that pick files one card, not how long pick takes, and checked the filing, not the default command.

## Options
Reddit: not asked (internal state). A: only add -R (fixes 1, not the blocking). B: raise the route-start timeout (hides it, a slow board still delays every split run). C: split the filing into its own command, run detached after pick returned, with its own non-blocking lock (chosen).

## Fix
- Default titles command: `gh issue list -R REPO ...` for the board repo (tools/board_repo.py), and the manager repo too when it differs. No known repo, or any read failing: titles unreadable, nothing filed.
- New command `p0_step.py file-cards` with a non-blocking lock (a second run exits at once); `pick` no longer files.
- route-start starts file-cards as a detached child (own session, log p0-step-file-cards.log in the planner state dir) once pick returned.
- Tests: tests/runner/test_p0_step_user_key_card.py (-R, manager repo, no repo, slow board under 5 s, second file-cards not blocked), tests/test_route_start_p0_step.sh case 24. Mutants: drop -R, file inside pick again, drop the spawn: each fails a test.
- Proof signal: the scorecard line "user keys older than 12 h with no card" stays 0, and the log file shows "card filed" lines.
