# 0056: every open RCA PR conflicts after any RCA merge, because all of them append to the same last rows
<!-- Index: RCA 0056: pain rows conflict on every RCA PR || 7 worker rebase runs in 6.3 h on 2026-12-29 only to re-add pain rows; lesson 489 was never applied to the pain catalog (part of #1728) -->

Found: 2026-12-29, manager, while re-approving PRs 3684 and 3688 after their rebases (secretary items 8804, 8805). Part of #1728.

## Symptom
On 2026-12-29 from 07:06 to 13:26 CST, 7 worker runs on 7 PRs (3659, 3665, 3583, 3690, 3688, 3700, 3684) reported a rebase whose conflict was in the same three files: modules/pain/catalog.json, tests/pain/rca-signals.json and tests/pain/test_catalog.py. Each report says the same thing, for example "main gained RCA 0043 rows in the same spots where this PR adds RCA 0045". At 13:33 the manager resolved the same conflict by hand on PR 3701.

- On main, those files changed in 20, 19 and 17 commits in 72 h.
- At 13:35, 5 of the 10 open PRs added a pain row (3681, 3684, 3688, 3701, 3706). Each RCA merge makes the other 4 CONFLICTING.
- A conflict run uses the PR's fix runs first. Past MAX_FIXES it is a rebase run, capped at MAX_REBASES 3, plus 3 for P0 work (tools/route-cards-to-workers, `fix()`). PR 3665 used 6 of 6 rebases before it merged; PR 3688 is at 3 (routes.db).
- Every conflict also drops the manager's OK, because the head moves. The PR then waits for CI and a new review at the new head.

## Cause chain
1. Why do they conflict? Every RCA adds one row at the end of three lists: the `rcas` map in catalog.json, the `rcas` map in rca-signals.json and the OWNERS map in test_catalog.py. RCA numbers only grow, so every branch edits the same last line (the JSON comma) and adds after it. git cannot merge two edits to the same lines.
2. Why does every RCA add rows there? The pain catalog test (tests/pain/test_catalog.py) needs each wiki/rca page to have a row in all three tables. That rule is right: it keeps the pain system and the RCAs in step.
3. Why can the merge not do it alone? GitHub's merge does not use a .gitattributes merge driver like `merge=union` (lesson 489; GitHub community discussion 9288 is still an open request). A union merge would also break the JSON commas.
4. Why does it cost an LLM run? The router meets a conflicting PR with a rebase run (tools/route-cards-to-workers, `fix()`). A worker then reads the conflict, keeps both sides and fixes the commas: mechanical work done by a model.

## Why nothing caught it
- The fix is already a lesson here: "If many PRs add a line to the same file, give each its own file in a directory and have the reader glob it" (lesson 489, 2026-12-14; also lesson 2172). Decisions 0065 and 0176 applied it to two files, and tests/pain/uncovered.d (#1995) applied it to one pain list. The three row tables kept the appended form.
- The rule lives only in lessons. No check finds a new file that many PRs append to, so each hot file is found by hand, after the cost (rule 3, "Enforce principles").
- Rebase runs are logged one by one. Nothing counts how many runs went to the same file.

## Research
- Towncrier (changelog tool): it gathers "news fragments", one file per change, instead of one shared changelog file that "causes merge conflicts"; the combined file is built at release time. https://towncrier.readthedocs.io/en/trunk/
- GitLab moved from one changelog to one YAML file per entry for the same reason. https://about.gitlab.com/blog/solving-gitlabs-changelog-conflict-crisis/
- A test on shared lists: rows merge cleanly only with an unchanged line between them, and sorting alone did not stop conflicts. https://zylos.ai/research/2026-11-17-parallel-prs-shared-registration-lists
- `merge=union` is not used by GitHub PR merges (open request). https://github.com/orgs/community/discussions/9288
- Community opinion, Reddit r/git (2 threads, comments read): everyone who answered the real question said split the file into one file per item and assemble at build time ("a single shared file is a smell", u/zziTizz, 13 points); GitLab's changelogs/ folder was the cited example; `merge=union` was the cheap fallback, with a warning that it can produce bad output silently. https://reddit.com/r/git/comments/5bgz9q/how_best_to_deal_with_a_file_that_has_constant/ and https://reddit.com/r/git/comments/pgwabc/how_to_best_handle_conflicts_when_everyone/
- Stack Exchange: not checked (the fetch tools cannot reach it).
- Takeaway: every source and this repo's own lessons agree. One file per entry, and readers merge them.

## Options
- A. One file per RCA: modules/pain/rcas.d/NNNN.json holds that RCA's catalog row, signal, expect and owner. One loader merges the directory, and every reader of the three tables uses it. The three tables leave their files, so a new RCA adds one new file and never edits a shared line. Check (lesson 489): the merged tables before and after the move must be the same (chosen).
- B. A hot-file check, the enforcer for lesson 489: a daily clock job lists files changed by 8 or more merged PRs in 48 h, where each change only adds rows at the end. Each such file raises one alarm, keyed per file (chosen).
- C. The router resolves pain-row-only conflicts in code before it spends a rebase run (like RCA 0043 R4). It saves the run, but every PR still goes CONFLICTING and loses its OK after each merge. Rejected: A removes the cause.
- D. Insert rows in sorted order, or leave a gap line: new RCA numbers always land at the end, so the gap does not help (Zylos test). Rejected.
- E. merge=union in .gitattributes: GitHub ignores it, and it breaks the JSON. Rejected.

## Fix
Delegated as worker cards (part of #1728): A, then B. Each comes with a test that fails without it (tools/run-mutation).

Evidence (manager-only): kept-output 20261229-133707-vuKKcw.txt.
