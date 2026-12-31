# RCA: tools/new-rca-page kept writing the retired shared pain rows after ...
<!-- Index: RCA: tools/new-rca-page kept writing the retired shared pain rows after ... || #4507 -->

## Symptom
tools/new-rca-page kept writing the retired shared pain rows after #4480 moved them to rcas.d, so the scaffold failed on main

## Timeline
- #4484 added the scaffold for the shared rows.
- #4480 moved the rows to modules/pain/rcas.d; its PR did not touch the tool (0110 said it must).
- #4507: tests/test_new_rca_page.sh failed on main.

## Cause chain (5 whys)
1. The scaffold crashed on main: it appended to catalog.json rcas, which no longer exists.
2. #4480 changed the layout and did not update the tool.
3. The only reminder was a sentence in wiki/rca/0110, not a check.
4. The scaffold test ran in a temp clone, but nothing ran it in the #4480 PR.

## Why tests missed it
tests/test_new_rca_page.sh was red on main, and no gate ran it for a change under modules/pain.

## Why nobody noticed sooner (missing alarm?)
Nobody scaffolded an RCA between the two cards.

## Fix
tools/new-rca-page writes one modules/pain/rcas.d/NNNN.json; the test asserts that file exists, catalog.json and test_catalog.py are unchanged, and a mutant that writes a catalog.json row fails.

## Prevention
- A layout change must grep for the tools that write the old layout (lesson 4507).
- Test runs in the PR already cover this test; it is no longer red.
