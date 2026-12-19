# Plan: rename the levels to match model sizes (#267)
<!-- Index: Rename levels to L1-L4 by model size (#267) || phase 1 built: words and marker; phase 2 (ids) later -->

Status: building: phase 1 built 2026-12-13 (#267); phase 2 (identifier rename) not started, optional.

Asked by the user on #239 (2026-12-13): number the levels by model size, smallest first. Today "L1" means the Sonnet support agent, so every old "L1" becomes "L2". Same method as the #227 rename ([gsu-run-rename.md](gsu-run-rename.md)).

## Old -> new

- L1 = receptionist (Haiku). Old: no number.
- L2 = support agent (Sonnet). Old: L1.
- L3 = workers, claude2 and up (default model, Opus per #239). Old: no number.
- L4 = manager, claude (default model, Opus per #239). Old: no number.

Only one old name exists ("L1" = support agent), so one pass L1 -> L2 cannot rename anything twice. The glossary ([glossary.md](../glossary.md)) holds this table.

## What is true today (checked 2026-12-13, `grep -rIn -E '\bL[1-4]\b'`)
- About 40 files hit. Most `L1`..`L4` hits are test-case IDs (`check "L1 ..."`) or "CIS Level 1" -- not levels, not touched.
- Support-agent "L1" in: the `[L1]` comment marker (written by triage-issue-with-l1, read by route-start, triage-issue-with-l1 and the comms-app feed), the worker prompt in route-start, the model prompt, run-secretary.sh, wake-idle-claude.sh, dispatch-queued-cards, worker_card.py, report-l1-dispatch, stop-all-claude, daily reflection, modules/l1-support/README.md, the wiki index.
- No level number is used today for the receptionist, workers or manager.

## Phase 1: words and marker (this PR, no root, no restart)
- Prose, comments, prompts, log messages: "L2".
- The marker: new comments say `[L2]`. Readers accept `[L2]` and the old `[L1]`, because old comments stay on GitHub.
- History stays as written: plans, decisions, rca, reviews, lessons. Index lines that link to L1-named history get "(L1 = now L2)".
- Identifiers stay: module dir `modules/l1-support`, `triage-issue-with-l1`, `report-l1-dispatch`, env vars `L1`, `L1_DAILY_MAX`, `L1_DISPATCH`, `L1_LOG`, log `l1.log`, `l1-dispatch.txt`. The glossary says they mean L2.
- Test: `tests/test_level_names.sh` fails on stale "L1" meaning the support agent outside history and the identifier list, and checks the glossary table.

## Phase 2: identifiers (later, own card)
Rename the module dir, scripts, env vars and log path to l2 names. The env var `L1=` may be set in a live unit's environment, so readers take the new name first, then the old one, for 30 days. Worth it only if the old ids confuse the user somewhere they look.

## Phases

Phase 2 (identifier rename) is left out: it is optional and waits on a decision whether the old names confuse the user.

1. Phase 1, words and marker (built: #267)
