# Feature development guidelines (#3992)
<!-- Index: Feature development guidelines: numbered rules, why, how to check (#3992, part of #1728) -->

One page of rules for building a feature here. Most already exist elsewhere; this page gathers them with links. Each rule: what, why, how to check.

## Before you build
1. Write a plan in `wiki/plans/` first. Why: a reviewer can correct a plan cheaply. Check: the PR body starts with `## Plan`.
2. Record each significant decision in `wiki/decisions/NNNN-name.md` (number from `tools/next-wiki-number wiki/decisions`). Why: later readers need the reason. Never edit an accepted record; supersede it.
3. For a user interface read [ux-principles.md](../ux-principles.md) first and add new principles with a test.
4. Before you replace a system, write its feature list and where each feature is documented. Mark each gap as a card. Why: a replacement silently drops what nobody wrote down. Check: the list exists and every gap has a card number. Example: `wiki/reference/router-features.md` (once it exists).

## While you build
5. Keep old and new behind a switch and run the new one in shadow (output logged, not acted on) first. Why: you compare real results before anyone depends on it. Check: the switch defaults to old.
6. One test and one mutation check per rule. A mutation breaks the code on purpose and the test must fail. Use `tools/run-mutation`. Why: a test that cannot fail proves nothing.
7. Sanitize: no secrets, IPs, hostnames or personal data in code, docs or examples (CLAUDE.md, rule 8).
8. Update the inventory in the same change: `wiki/inventory/projects.md`, `wiki/inventory/dependencies.md`.
9. Add every new wiki page to the index with an `<!-- Index: TITLE || NOTE -->` line near its top.

## Before you open the PR
`tools/grade-worker-pr --preflight BODYFILE` checks these ten, and the reviewer uses the same list ([review-worker-prs.md](review-worker-prs.md)):
- stat: the PR body's `git diff --stat` is the real one (`--fix-stat` writes it). A code fence inside `## How to test` fails it too: those are phone steps, no code (#4139, RCA 0060).
- counts: numbers in the body match the diff.
- rca: a title that says fix or bug needs `RCA: wiki/rca/NNNN-name.md` (on main or in the PR) or `RCA: none WHY` (3+ words) in the body (#4005, decision 0276). Only `grade-worker-pr N` reads the title, so `--preflight` passes it.
- tests: a changed file has "test" in its path (docs-only diffs pass).
- mutation: the body reports a mutation result.
- ascii: no emojis or non-ASCII characters.
- width: code lines at most 38 columns.
- lesson: a lesson file, a decision record, or `Lesson: none because REASON`.
- source: a cited source (bare `#N`, a doc URL, or command output).
- size: at most 400 changed lines and 15 files, or `Size: one unit because REASON`.

`--preflight` also refuses "part N" (or "part N of M") in the body's `## Plan` section when it names neither "(part of #N)" nor "(PR n of m)": add one of those two forms to the title, so a partial PR never verifies the whole card (#4511, RCA 0115).

## See also
[how-worker-flow-works.md](how-worker-flow-works.md), [worker-notes.md](../worker-notes.md).
