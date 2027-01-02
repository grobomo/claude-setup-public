# RCA: retire-steps PRs go red and wait for a person (#4928)
<!-- Index: RCA: retire PRs red on live counts, hand OK || fixed in #4928, part of #1728 -->

Topics: workers testing

Found: 2026-12-31, planner draft dl-b80a43a2. Third break of this class.

## Symptom
- PR 4172 (retire #3382) red for 4 h: run-local-tests said "FAIL: no login step found" and "FAIL: found at least one login step (0)". It removes the only queue file with a login run step.
- Before it: dl-261c47c2 (stale retire PR 3591) and dl-92716947 (PR 3726 red, allowlist line, #4145). Each was patched once, after it happened.
- PR 4184 was green for 2 h and waited for the manager's hand `approve-pr` (body "Protected path: needs the manager's OK"; manager branch, so the sweep stays silent without a .ok).
- The only signal for 4172 was the watchdog OLD PR alert.

## 5 whys
1. Why red? Two lints required n >= 1 login steps among the LIVE wiki/queue/*.steps files; retiring the last one made n = 0.
2. Why count live data? "Assert at least one match" guards a regex that silently matches nothing, but it was put on data that legitimately empties.
3. Why did nothing catch it before the PR? retire_steps() pushed the branch and opened the PR without running any test; CI was the first run.
4. Why did it wait for a person? A retire PR touches wiki/queue (protected) and is a manager branch: the sweep merges only with a .ok, and only a hand `approve-pr` wrote one.
5. Why a third time? Each fix patched the case (retire_tests() line, allowlist line), not the class: no test ran on the retire branch, and no check said a retire PR is safe.

## Options
Rule 7 research (web search only; Reddit is blocked for my tools and was not read; Stack Exchange had no direct hit).
Community/project practice (labeled opinion, not official docs):
- Fixtures over live data: sshconfig-lint keeps its lint inputs in tests/fixtures (https://docs.rs/crate/sshconfig-lint/latest/source/tests/integration.rs); Firefox lint tests ship their files under tools/lint/test/files (https://searchfox.org/firefox-main/source/tools/lint/test).
- Live-data coupling is fragile: sqlfluff's config test asserts on the current removed-keys list and says to update the test when it changes (https://sources.debian.org/src/sqlfluff/3.5.0-2/test/core/config/validate_test.py). A tests-read-live-/data issue shows CI passing only because the path was absent (https://opentoall.onrender.com/issue/212/).
- Hermetic gate, live as drift detector: Samuel (https://samuelpkg.github.io/samuel/reference/testing/), Bazel (https://bazel.build/basics/hermeticity.md).
Count: 5 independent sources, all agree with the chosen direction; none found that asserts a count on live data. Topic + github search found no existing tool to reuse.
A: patch the two tests only (fixes 1-2, not 3-4). B: also run tests before the push (fixes 3). C: also a deterministic .ok for a pure-deletion retire PR (fixes 4). Chosen: C (includes A and B).

## Fix
- tests/test_gsu_steps_login_limit.sh, tests/test_queue_login_step_limit.sh: no count assert on live data; a fixture (tests/fixtures/login-step.steps) proves the match. The other five tests that loop over wiki/queue/*.steps were audited: none asserts a count (they skip when no file matches).
- tools/approval-queue: retire_steps() runs every tests/*.sh|py that names wiki/queue inside the worktree before the push. A failure: no branch, no PR, the failing test printed, one card per card set (state file).
- approve_retire_prs(): a PR gets the .ok (tools/approve-pr) only if every file is the steps file, its test, a local-tests.d conf or the hermetic allowlist, the diff adds no line, each card has the "gsu batch: your steps passed" comment, and CI is green at head. Decision 0347.
- Tests: tests/test_retire_pr_gate_4928.sh. Mutants: skip the pre-push tests; allow an extra file; break the fixture: each fails a test.
- Proof signal: no retire PR open longer than 1 h without a merge (watchdog OLD PR alert stays silent for them).

## System that prevents it
Enforced by: tests/test_retire_pr_gate_4928.sh and tools/approval-queue (retire_tests_fail, retire_pr_ok_reason)
Proof signal: retire PRs open over 1 h without a merge: 0
Check: bash tests/test_retire_pr_gate_4928.sh
