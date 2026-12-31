# RCA: new RCA pages missed the pain catalog row, signal row or scenario a...
<!-- Index: RCA: new RCA pages missed the pain catalog row, signal row or scenario a... || #4484 -->

## Symptom
new RCA pages missed the pain catalog row, signal row or scenario and went red in CI

## Timeline
7 of the last 24 worker PRs that added a wiki/rca page needed a fix-up push (PRs 3732, 3728, 3688, 3687, 3684, 3683, 3681). Each cost one red CI run of 7-20 min. Found by planner draft dl-40f712cc, card #4484 (part of #1728).

## Cause chain (5 whys)
1. The PR went red. Why: `tests/pain/test_catalog.py` wants, for every wiki/rca page, a row in `modules/pain/catalog.json`, one in `tests/pain/rca-signals.json`, a hand-written OWNERS entry, and `test_rca_cases.py` wants the generated scenario dir (`tests/pain/gen_scenarios.py`).
2. Why did the worker not add them: nothing told them at write time. `wiki/rca/README.md` named only the page template.
3. Why did the pre-push hook not catch it: it runs only static and local-only suites (#2228); the pain tests run in CI only.
4. Why was the rule only in a test: the pain catalog (#1763) added a rule to every RCA author without touching the place the author reads (the README) or the place the author pushes (the hook).
5. Why: a rule that lives only in a CI test is learned by failing it, once per worker.

## Why tests missed it
They did not miss it: they caught it, 7-20 min late. The checks take about 3 s (test_catalog 0.2 s, gen_scenarios --check 0.2 s, test_rca_cases 2.1 s); only the place they run was wrong.

## Why nobody noticed sooner (missing alarm?)
Each fix-up looked like a one-off. No count of RCA PRs that needed a second push existed until the planner draft.

## Fix
Option (c) of the card, both parts: `tools/new-rca-page SLUG KIND --text SYMPTOM` writes the page, the catalog row, the signal row, the OWNERS entry and the scenario dir for the layout on main, then runs its `--check`; `.githooks/pre-push` runs `tools/new-rca-page --check` when a push touches wiki/rca, the pain rows or the pain scenarios. The README names the tool. Pinned by `tests/test_new_rca_page.sh` (scaffold passes the checks in a temp clone; each missing piece fails; the hook refuses a bare page).
Why both: the tool stops the mistake at write time; the hook catches a page written by hand or a row edited away, at 3 s cost.

## Prevention
- Done: the tool, the hook step, the README section.
- #4480 moves pain rows to one file per RCA (modules/pain/rcas.d). The tool writes the layout on main; that card must update `tools/new-rca-page` (the `add_row` calls) in its PR. The `--check` and the hook need no change: they run the tests.
