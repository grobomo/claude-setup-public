# Report: essence transfer tests, step 5 (#1029)
<!-- Index: Report: essence transfer tests, step 5 (#1029) -->

Plan: [essence-transfer-tests](../plans/essence-transfer-tests.md). Ask: #68.
Written 2026-12-17 from what the public repo holds. Results of runs are
private by design (hidden answers), so this page lists what is
known, not scores.

## Short answer
The question "does a second Claude work like me?" is NOT answered yet.
The tools to answer it are built and tested. No BARE or ESSENCE run
result exists in the public repo. This page does not guess scores.

## What exists
| Step | State | Evidence |
|---|---|---|
| 1 scoring script `compare-claude-runs` | done | 26 offline checks, break test caught |
| 2 task files, ME baseline | done 2026-12-08 | ME 8/8, 8/9, 8/8, 7/7 on tasks 1-4 (results private); task 5 added later (#107) |
| 3 essence bundle | done 2026-12-09 | 17 checks; real bundle 247 files, scan clean |
| 4 runner (ssh and local-user variant) | built | 44 and 11 checks |
| 4 BARE runs | no result found | see "Missing" |
| 4 ESSENCE runs | no result found | see "Missing" |
| ME baseline task 5 | not recorded here | private |

## Missing runs (to finish step 4)
Five tasks x two modes = 10 runs; none has a result I can read.
- BARE: tasks 1, 2, 3, 4, 5.
- ESSENCE: tasks 1, 2, 3, 4, 5.
- ME task 5 baseline: confirm in the private repo.
If runs were done, their traces are in the private repo: a person
with access should run `compare-claude-runs` on each pair and add the
table below. Otherwise run `pack-essence-runs-for-local-user.sh`
(one gsu step, needs the user) and drive the runs.

Table to fill in, one row per task:
| Task | Result ME / BARE / ESSENCE | Trace Jaccard BARE / ESSENCE | Method checks |
|---|---|---|---|
| 1 lookup + cite | | | |
| 2 vet software | | | |
| 3 fix + prove | | | |
| 4 reply to user | | | |
| 5 decide + record | | | |

## Findings that are reusable now
These come from building the tests, not from the comparison.
- A copied login can be refreshed during a run and lock out the
  original: compare after the run and copy back (lesson 68, in
  lessons.md "a copied login can lock out the original").
- The Stop hook forces extra turns in `claude -p`; essence runs keep
  only PreToolUse hooks (module README).
- Deny rules still hold with `--dangerously-skip-permissions`.
- The pack must respect the 10 MB gsu-file limit (lesson in
  lessons.md, #107).
- Session transcripts keep tool inputs but not text before a tool
  call, so ME answers go in an end-marker heredoc.
- A report step needs its data readable by the one writing it
  (new lesson 1029-report-needs-readable-data.md).

## Decide what else the essence needs
Cannot be decided without BARE vs ESSENCE data. Open question for
the user once runs exist: is a gap worth more bundle content?
