# RCA 0071: new tests without the hermetic header went red in CI
<!-- Index: RCA 0071: headerless new tests || pre-push missed the #4089 header rule (#4199, #1728) -->

## Symptom
On 2026-12-29 four PRs (#3736, #3759, #3760, #3762) failed run-local-tests in CI on tests/test_tests_have_hermetic_header.sh: each added a tests/*.sh without `. "$(dirname "$0")/lib/hermetic-header.sh"`. Each cost one full CI round (7-20 min) and a fix run.

## 5 whys
1. Why red? A new test lacked the header that #4089 made mandatory the same day.
2. Why did the worker not add it? The worker prompt and wiki/worker-notes.md did not name it; workers copy older tests, and most older tests (on the allow-list) have no header.
3. Why did pre-push not refuse it? Pre-push fast mode (decision 0178) runs only static checks and "# local-only" suites; test_tests_have_hermetic_header.sh runs only in CI.
4. Why only in CI? It is a whole-suite test, too slow for the fast mode, and no cheap per-file check existed.
5. Why did nothing flag the gap? A new rule landed with its CI test but no pre-push or guidance step: no checklist asks "where does a worker first learn this rule?".

## Why the system let it happen
Rules enforced only in CI are found one CI round late. Copying a neighbour test spreads the old (allow-listed) form.

## Fix (#4199)
- .githooks/pre-push: grep-only check: each added or changed tests/*.sh in the pushed range must contain the same `lib/hermetic-header\.sh` pattern, unless on tests/hermetic-header-allowlist.txt. Refused with a one-line hint.
- tests/test_pre_push_hermetic_header.sh proves it in a temp repo and that the hook and suite share the pattern.
- wiki/worker-notes.md names the header.
