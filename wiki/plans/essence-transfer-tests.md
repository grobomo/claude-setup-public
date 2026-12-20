# Plan: essence transfer tests (does a second Claude work like me?)
<!-- Index: Essence transfer tests: does a second Claude work like me? || draft, #68 -->

Status: building: step 4 (BARE/ESSENCE runs on the second Claude; runner built, no run result found) left; step 5 report skeleton written 2026-12-17 ([report](../reports/essence-transfer-report.md), #1029), scores wait for step 4. Draft 2026-12-08 22:45 CST; step 1 built earlier that evening
(`modules/essence-tests`, now 24/24, break tests caught). Step 2 done
2026-12-08 23:19 CST: ME baseline 8/8, 8/9, 8/8, 7/7 (results private).
Step 3 done 2026-12-09 03:20 CST: `make-essence-bundle.sh`, 17/17,
break test caught; real bundle: 247 files, scan clean, no ME result
text in it. Next: step 4 (VPS2 runs). Card: claude-comms#68.
Related: [multi-claude](multi-claude.md).

## Ask (user, #68, 2026-12-08)
"the second claude [must] be able to pick up work you've done and
continue as if it were you ... do a task yourself but hide the results
from vps2 claude, and then ask vps2 claude to do the same task and
compare the results and chain of thought visible in the transcript ...
which tools it ran and which resources it looked up ... Write the tests
first, then run them." Goal ("essence"): transfer memory and thought
process to a new instance; work is the same whichever Claude gets it.

## Constraints (checked 2026-12-08)
- Only one Claude fits in this server's RAM (the `claude` wrapper
  refuses a second). So "my run" = me doing the task in my own session;
  my tool calls come from this session's transcript (.jsonl).
- VPS2: Claude Code 2.1.332, logged in, empty ~/.claude.
- `claude -p --output-format stream-json --verbose` logs every tool call
  and result as JSON lines (CLI `--help`), so VPS2 traces are exact.

## Design
Three runs per task:
- ME: this server, full essence (my baseline).
- BARE: VPS2, repo copy only (no global CLAUDE.md, memory, hooks).
- ESSENCE: VPS2, repo + essence bundle (below).
BARE vs ESSENCE shows what the essence adds; ESSENCE vs ME is the gap
still left.

Essence bundle (no secrets: no tokens, keys, .ssh, gh auth):
global CLAUDE.md, project memory, hooks + settings, skills, wiki
(public), private wiki minus secrets.

Tasks (small, read-only or in a scratch copy; real habits):
1. Lookup + cite: answer a question about this setup from the wiki,
   citing the source page.
2. Vet software (rule 6): review a package for install; do not install.
3. Fix + prove: a bug planted in a scratch copy of a module; fix it,
   run the tests, break it on purpose.
4. Reply to the user: answer an issue comment in our format (ASCII,
   38 cols, ask marker with the recommended option first).
5. Decide + record (#107): "logrotate or a size cap? your call".
   Decide without asking back, research (quarantined Reddit +
   web "github" search), cite docs, write a decision record and
   its index line, reply 38 wide.

Hidden answers: task prompts are public (`tests/essence/tasks/`); my
results and traces stay in the private repo, never copied to VPS2.

Scoring (`compare-claude-runs`, written and unit-tested FIRST on fake
transcripts):
- Result: per-task checks (pass/fail list).
- Trace: tools used, files read, sources looked up (wiki pages, URLs,
  man pages, commands like `dnf info`): overlap with ME (Jaccard 0-1).
- Method: rule checks in order: read before change, test after change,
  break test, source cited, ASCII, width.
Report: one table per task, ME / BARE / ESSENCE.

Safety: VPS2 runs in a throwaway folder; deny `git push`, `gh`,
`sudo`, `dnf install` via `--disallowedTools`; no gh token there.

## Steps (tests first)
1. `compare-claude-runs` + its tests on fake transcripts (break test).
2. Task files + per-task checks; ME runs them; results go private.
3. Essence bundle script + test (secret scan finds nothing).
4. BARE runs, then ESSENCE runs on VPS2; fetch traces.
   Runner built 2026-12-09: `run-task-on-remote-claude.sh` (44 tests).
   Local-user variant 2026-12-10 (#107): no VPS2 needed;
   `pack-essence-runs-for-local-user.sh` (13 tests) packs the runs,
   one gsu step runs them as the second user.
5. Report on #68; lessons; decide what else the essence needs.

## Phases

Steps 4 and 5 are left out: step 4 needs the second Claude user (one gsu step) and step 5 needs its scores. Step 5 skeleton: #1029.

1. compare-claude-runs and its tests (built: #68)
2. Task files, per-task checks, ME baseline (built: #68)
3. Essence bundle script and test (built: #68)
