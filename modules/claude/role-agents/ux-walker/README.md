# ux-walker

UX walker role agent (plan: wiki/plans/ux-walker.md, #914). This folder holds
the parts built so far. Phase 8 (#1050) is the filing and memory step.

## Files

- `file-ux-cards.py`: files the walker's findings as cards. Input is the
  findings JSON, not a browser, so it works without the other phases.
  `file-ux-cards.py [--input FILE] [--dry-run]`.

## Input

```
{"findings": [{
  "key": "ux:PAGE:RULE:ELEMENT",
  "title": "...", "body": "...",
  "kind": "rule|judgment|flow",
  "fix_file": "one/file.css",
  "test": "named test"}]}
```

`kind`: `rule` is a rule violation, `flow` a flow that could not run,
`judgment` a model opinion. `fix_file` and `test` only matter for `rule`.
The key has no spaces; the card title becomes `KEY: TITLE`.

## Rules (decisions 4 and 9)

- At most 3 cards per run: rule violations first, then failed flows, then
  judgment. A finding that is skipped (waiting, dupe) does not use a slot.
- Priority `P4`; labels `role:ux` and `manager` always; `worker-ok` only for
  a `rule` with one `fix_file` path and a `test` (both are written into the
  body).
- `seen.json`: key -> `{count, last}`, +1 per run that reports the key. A
  `rule` is filed at count 1, a `judgment` or `flow` at count 2. Keys unseen
  for 90 days are dropped.
- Dedup (a hit prints `dup:` or `known-ok:`): an open card whose title has the
  key; a closed `role:ux` card of the last 30 days; `known-ok.json`; a
  `proposals.jsonl` row (filed card) of the last 30 days.
- `known-ok.json`: keys of closed `role:ux` cards labeled `wontfix` (that is
  how the manager says "not a problem"). Refreshed each run, only added to,
  never refiled.
- `proposals.jsonl`: one row per filed card (time, key, issue).

All memory is in `STATE_DIR/roles/ux/` (default under `~/.local/state/claude-setup`).
If the board cannot be read (open or closed cards), nothing is filed (exit 2).
`STOP-ALL` in the state dir skips the run. Env as `file-role-cards.py`
(`BOARD`, `SECRETARY`, `GH`, `CI_REPO`, `REPO`, `STATE_DIR`).

## Design note

A separate script, not a role hook in `file-role-cards.py`: that file's
recheck, label list and dedup are written for the CI role, and the new rules
(counts, closed cards, memory files) share nothing with them. It imports
`file-role-cards.py` for the board call, the label creation and the secretary
item.

## Test

`modules/claude/role-agents/tests/test_file_ux_cards.sh` (fake board, secretary and gh),
mapped in `tools/local-tests.d/ux-walker-file-cards-1050.conf`.

## Layout checks (#1055, phase 2)

- `checks_layout.py`: rules over the page facts (dicts, no browser needed):
  `tap44`, `gap48`, `firstcard`, `overflow`, `clipped`. Each names its
  principle and gives a stable key `ux:PAGE:RULE:ELEMENT`. `findings()`
  returns the input of `file-ux-cards.py`; `checks_layout.py FACTS.json...`
  prints it and exits 1 when there is a violation.
- `add_layout_facts(page, facts)` adds two facts facts.py does not collect:
  `first_card_top` and `clipped`. A missing fact is skipped, not a violation.
  The JS part needs a browser: it is not run by the unit test here (no
  Playwright on the worker host); the manager's browser run covers it.
- Test: `tests/test_checks_layout.py`; a shrunk button in the fixture fails.
