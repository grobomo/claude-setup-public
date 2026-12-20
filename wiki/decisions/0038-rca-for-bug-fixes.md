# 0038: every bug fix needs a root cause analysis
<!-- Index: 0038: every bug fix needs a root cause analysis -->

Status: accepted 2026-12-10 CST (user asked for it on #128:
"troubleshooting root causes not just patching the surface").
Undo: remove `rca_problem` from tools/ship.

## Context
The secretary "since" mark bug ([RCA 0001](../rca/0001-secretary-since-mark-stuck.md))
had two causes and a missing alarm. A quick fix of the first
cause alone would have left the others.

## Options
1. Rule in CLAUDE.md only: easy to forget, nothing checks it.
2. Ship gate: tools/ship refuses a fix commit without an RCA
   line (chosen).
3. CI check on every commit: also catches commits made without
   ship, but the push already happened by then.

## Choice
Option 2. A message matching `\b(fix|fixes|fixed|bug|bugfix)\b`
(any case) needs `RCA: wiki/rca/NNNN-name.md` (existing file)
or `RCA: none WHY` (3+ words). Pages use the template in
[rca/README.md](../rca/README.md). Each prevention item is done
or gets a board card.

## Why
Checked by a tool, at the moment of shipping, with tests R1-R6
in tests/test_ship.sh (a mutant without the gate fails R1-R3).
Limit: a fix described without the word "fix" slips through;
the RCA habit still has to come from me.
