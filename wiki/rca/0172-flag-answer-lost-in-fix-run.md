# RCA: a FLAG answer never reached fix and wake runs (#4716)
<!-- Index: RCA: FLAG answer lost in fix runs || fixed in #4716, part of #1728 -->
Topics: workers

Found: 2026-12-31, planner draft dl-c905bc49. Part of #1728.

## Symptom
Seen on #4446: the manager answered a worker FLAG; the next run was a rebase (fix) run; it had no answer and flagged the same thing again. Read from the code: in tools/route-start only build_prompt took `answer_of(...)`; fix_prompt and wake_prompt had no such input.

## 5 whys
1. Why did the rebase run flag again? Its brief did not hold the answer.
2. Why? fix_prompt and wake_prompt never call answer_of; only the start path does (#2179 added it to build_prompt only).
3. Why was the answer wired in one place? #2179 assumed the run after a FLAG is a fresh start. A PR past the fix cap or in conflict makes the router choose a fix run instead.
4. Why did no test catch it? The #2179 test built only the start brief; nothing compared the three run kinds.
5. Why did the worker flag instead of closing its replaced PR? Without the answer it could not know the card was already met.

## Options (rule 7; community search not possible here, no Reddit access, asked via broker)
- (a) fix and wake prompts take the answer and append it as a fenced block. Small, keeps run kinds.
- (b) after a FLAG answer always start a fresh run. Discards the PR branch and conflicts with the router's cap logic.
- (c) one brief builder for all run kinds. Best long term but a big refactor of three prompts with different rules.

## Choice
(a) now: one helper `answer_block` used by both. (c) stays open as a later refactor. Test: tests/test_route_flag_answer_fix_run.sh; mutations that drop the block from either prompt fail it.
Proof signal, 7 days after landing: no card in worker-flags.jsonl has the same flag again after an "answer" row.
