# 0040: tests run by hand file real cards on the board
<!-- Index: RCA 0040: tests run outside the hermetic runner file real cards || fakes are opt-in, the real gh is the default; 26 junk P4 cards -->

Found: 2026-12-29 (first evidence kept 05:46 CST), by the manager, card #4065. The manager's own hand run of PR 3603's tests filed 14 cards. Fix: the cards under Choice.

## Symptom
26 open P4 cards on the board are test leftovers, in 3 batches with the same titles ("Flake hunt in CI history", "Dead tools", "Stale wiki pages", ...). None has a comment. Two junk labels exist too: pin-of-20 and assign-of-20.

    day    cards        made (UTC)
    12-22  #2189-#2195  19:16-19:17
    12-29  #3905-#3909  00:07-00:08
    12-29  #4049-#4062  11:31-11:34

#1071-#1075 have the same titles but are real cards from 2026-12-17 (closed, 9 comments each).

## Timeline (CST)
- 2026-12-22 13:16: batch 1, 7 cards. Source unknown.
- 2026-12-28 18:07: batch 2, 5 cards. The manager's session log for 18:00-18:09 shows only secretary and journalctl commands, so it was not a test the manager ran. The gh call log would name the caller, but its oldest row is from 2026-12-29 02:43, so the source is lost.
- 2026-12-29 01:33: board lint prints "#2189 and #3905 may be duplicates", one of 96 duplicate hints. Nobody acts on it.
- 2026-12-29 05:31: batch 3, 14 cards plus the label assign-of-20. The manager ran PR 3603's tests with a loop of plain `bash "$t"` from the PR worktree, not with tools/run-local-tests. The gh call log shows 14 `issue create` and 1 `label create`, all from file-standing-card.

## Cause chain
1. Why did a test file real cards? A router test runs the router's standing step. With no `ROUTE_STANDING_CMD` set, the router runs the real tools/file-standing-card (tools/route-cards-to-workers:778). That calls tools/board add, which calls the real gh with the real board config. 52 of 60 router tests do not set `ROUTE_STANDING_CMD`. tools/pin-worker does the same for labels: with REPO set or found in board.env, it runs the real `gh label create` (tools/pin-worker:24-25). Only one of the pin-worker calls in tests/test_pin_worker.sh fakes it (:106).
2. Why did the real gh have credentials? The test ran outside tools/run-local-tests. That runner swaps HOME and the XDG dirs for a fresh temp dir (tools/run-local-tests:300-304), so gh finds no login and board.env is missing. Run by hand, the test gets the real HOME, and with it the real gh login and board config. The runner has no "run one test" mode, so a hand loop over a few tests looked like the quick path.
3. Why did nothing stop the repeat cards? Each guard keeps its memory where the test fakes it:
   - file-standing-card dedups by id and by title in its state file (lesson 2419). The test points STATE_DIR at a temp dir, so the state is empty each run.
   - The board's twin check needs a file path named in both bodies (tools/board:2549). These Plan bodies name no path, so it never matches.
   - The twin check reads only the newest 500 open issues (tools/board:2591). The board has 835 open, so batch 1 is outside the window.
4. Why is the real gh the default? Fakes are opt-in. Each tool reads an env var for its fake, and the default is the real thing. A test that forgets one var reaches the real board. Lesson 617 found the same class earlier ("that test would call the real gh with the real board config"), and fixed it with one more fake in one test. That fix was per test, so the class stayed.
5. Why did nobody notice for 7 days?
   - CI has no board credentials, so CI never leaks; only hand runs on a host with a gh login do.
   - The gh shim logs every call, but nothing reads the log for writes from tests.
   - P0 has been on (#1728), so workers start only P0 cards. Nobody starts a P4 card, so nobody sees the junk.
   - The lint hint was there, but as one of 96 duplicate hints.

## Why tests missed it
No test checks that a test cannot write to GitHub. The hermetic runner is the only guard, and it works only when it is used.

## Options (research, rule 7)
- F1. A Claude hook that blocks `bash tests/...` typed as a command. Weak: the batch 3 loop ran tests from inside a script, which a command hook does not see.
- F2. A write guard where real gh writes pass: the gh shim (tools/gh-shim/gh) and tools/gh_limit.py refuse write verbs (`issue create`, `label create`, `api -X POST`, graphql mutations, ...) when HOME, STATE_DIR or XDG_STATE_HOME is under /tmp or TMPDIR. Loud: exit non-zero, log one line naming the caller. It covers every source, also the unknown one behind batches 1 and 2. First grep the real callers that use a /tmp state dir.
- F3. Clean-up and dedup in the board tool: a `board drop N REASON` verb that closes a junk card with its reason (no raw gh), and `board add` refuses an open card with the same title and the same body, with or without a file path.
- F4. The missing fakes: `ROUTE_STANDING_CMD` in the router tests that reach the standing step, and `PIN_LABEL_CMD` / `ASSIGN_LABEL_CMD` in the pin and assign tests.
- F5. Each test sandboxes itself: a `run-local-tests --test FILE` mode, and a shared header that re-runs the test through it when it is run by hand. A meta test fails for any new test without the header. Also makes one-test runs easy, so the hand loop is not the quick path.
- F6. Take the gh login away from tests: gh credentials only for named callers (opt-in). Rejected for now: every tool that writes GitHub would change at once.

Community opinion (not official docs):
- Reddit r/ExperiencedDevs ("Wiped my company's production DB last week", score 2581): "why were you able to" beats "who did it", and the fix was tooling, not blame. One firsthand account: production writes go through a separate break-glass path.
- Reddit r/devops (integration tests thread): test runs get their own throwaway environment and mocks for outside systems.
- A Level Up Coding write-up ("Our test suite was talking to production ... launched it 83 times in three days", read from a search summary only): a guard that refuses outside calls must also record each attempt and fail the test that made it, or a swallowed error hides it.
- Stack Overflow and Server Fault: not checked (the fetch tools could not reach them).

So: no live credentials in tests (F5, F2), and a guard that is loud, not silent (F2 logs and fails).

Existing projects (web search "github hermetic test runner block network writes gh"): hermetic-seal (PyPI) blocks network calls under pytest, Python only. navikt/cplt wraps coding agents and gates destructive gh commands. Neither fits bash tests that call gh. The repo's own runner and shim already sit in the right places, so build on them.

## Choice
In order:
1. F2, the write guard (the class guard; covers unknown sources).
2. F4, the missing fakes (stops the known leaks now).
3. F3, `board drop` and the exact twin check. Then each of the 26 cards gets `board drop N "test leftover, RCA 0040"`, and the two labels are deleted with a changelog row.
4. F5, `--test` mode and the header.

## Fix
None in this page. Each fix is a card, and its PR names this RCA.

## Prevention
- F2 turns any new leak into a failing test with the caller named, not a silent card.
- Rule for tests: a test that runs a tool with a real-side default (gh, board, hub) must fake it. F2 is the enforcer: a missing fake now fails the test.
- Rule for the manager and workers: run PR tests only through tools/run-local-tests ([lesson 4065](../lessons/4065-run-pr-tests-only-hermetic.md)).

Sources:
- https://reddit.com/r/ExperiencedDevs/comments/1j2wrdv/wiped_my_companys_production_db_last_week/
- https://reddit.com/r/devops/comments/gl533z/where_do_you_run_integration_tests_and_how_do_you/
- https://levelup.gitconnected.com/our-test-suite-was-talking-to-production-claude-code-launched-it-83-times-in-three-days-36e14205bf63
- https://pypi.org/project/hermetic-seal/
- https://github.com/navikt/cplt
