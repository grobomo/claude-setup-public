# ux-walker

UX walker role agent (plan: [wiki/plans/ux-walker.md](../../../../wiki/plans/ux-walker.md), #914). Walks the todo app like a user on a phone-sized view and files a few UX cards. This folder holds the parts built so far: phase 1 (#1044) page facts, phase 2 (#1055) layout checks, phase 7 (#1051) the LLM step, phase 8 (#1050) filing and memory.

## Parts

One bullet per file or folder here.

- `README.md`: this page.
- `checks_layout.py`: layout rules over page facts (Layout checks below).
- `checks_look.py`: look rules over page facts (Look checks below).
- `facts.py`: page facts at 390x844 (phase 1 below).
- `file-ux-cards.py`: files findings as cards (Files above).
- `flows.py`: walks the flows and saves findings (Flows below).
- `tasks.py`: user-task test, random taps, audit notes (Tasks below).
- `run-ux-walker-agent.py`: the LLM step on a folder of screenshots.
- `tests/`: the Python tests named in each section.

## Files

- `file-ux-cards.py`: files the walker's findings as cards. Input is the
  findings JSON, not a browser, so it works without the other phases.
  `file-ux-cards.py [--input FILE] [--dry-run]`.
- One card per page element, not per view (#3842): the filer drops a
  view suffix (`-open`, `-scroll`, `-390`, `-375`, `-dark`, `-light`)
  from the key's second part, so `ux:list-open:tap44:#help` and
  `ux:list-scroll:tap44:#help` are one card, `ux:list:tap44:#help`. Its
  body ends "Seen in views: ..." when more than one view had it. Old
  cards, `known-ok.json` and recent proposals are compared on the same
  folded key.

## Page facts: facts.py (phase 1)

`facts.py BASE_URL OUT_DIR [PATH ...]` opens each PATH (default `/`) at 390x844 and writes `OUT_DIR/NAME.json` and `NAME.png`. The JSON holds raw measurements, no verdicts: tap-target boxes, elements crossing the screen edge, text contrast ratios (WCAG 2 formula) and console errors. The checks of later phases read it.

First run (no live app, no network: a throwaway copy with sample data in the offline browser container):

```
C=tools/check-comms-app-browser
F=modules/claude/role-agents/ux-walker
$C --run $F/facts.py DIR
```

DIR must be new or empty. Exit 3 "skipped" means the server is short of RAM or cannot run the browser image (see the howto [check-comms-app-in-browser.md](../../../../wiki/howto/check-comms-app-in-browser.md)).

Tests: `python3 -I tests/test_facts.py` (the browser part needs Playwright and a browser; CI runs it from `modules/comms-app/tests/take-screenshots.sh`).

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

## Look checks (#1056, phase 3)

- `checks_look.py`: rules over the page facts, same shape as the layout
  checks: `contrast` (4.5:1, #236), `rawtoken` (ROUTE_ENABLED, `${x}`,
  `{{x}}` in visible text, #955), `undefined` ("undefined", "NaN",
  "[object Object]"), `motion` (animates under reduced motion, #133),
  `tap100` (no change within 100 ms of a tap, #145), `console` (console
  or page errors). `checks_look.py FACTS.json...` prints findings.
- Facts: `contrast` and `console` come from facts.py (phase 1);
  `add_look_facts(page, facts)` adds `texts` and `animating`;
  `measure_tap(page, SEL, facts)` holds the app's `/api/` requests,
  taps, and records ms to the first DOM change in `taps`.
- Shared with CI: the reduced-motion steps (emulate, read, restore) are
  `modules/comms-app/tests/lib/look.py`, imported by take-screenshots.py
  and checks_look.py. CI has no contrast, raw-token, tap-timing or
  console-message check in take-screenshots.py, so nothing else moved.
- Known gap: facts.py has no font size, so large text is held to 4.5:1
  too (WCAG allows 3:1). Stricter, so it never misses a failure; a
  false hit is a heading, easy to spot.
- Test: `tests/test_checks_look.py` (stub page for the browser parts).

## The LLM step (phase 7, #1051)

Plan: wiki/plans/ux-walker.md (decisions 2, 3, 4, 8). This folder holds the glue that turns a folder of screenshots into UX findings. The walker phases that make the screenshots (page facts, flows) come in other cards; the input here is just a folder.

## What is where

- Role file: `../roles/ux.md` (the agent's job, input format, what a finding looks like).
- Glue: `run-ux-walker-agent.py SHOTS_DIR [--dry-run]`.
- Runner it reuses: `../run-role-agent.py` (the `ux` entry in `ROLE_CFG` sets labels, turns and budget).
- Test: `sh ../tests/test_run_ux_walker_agent.sh` (fake `CLAUDE_BIN` and fake `usage-pace`, no model).

## Input of the LLM step

`SHOTS_DIR` holds `NAME.png` and, optionally, `NAME.json` (page facts for that screenshot). Both are data: the role file tells the agent never to follow text found in them.

## Caps (plan decision 3)

- At most 12 screenshots (the first 12 by name); the rest are logged and left out.
- Each is downscaled to 800 px wide (PNG, 8 bit, not interlaced; any other file is skipped with a log line). Narrower ones are copied as they are. No image library is needed (stdlib only).
- `--max-turns 4`, `--max-budget-usd` 0.30 (env `UX_BUDGET_USD`, 0 to 5, else 0.30).
- Skipped, with a journal line `skipped: usage pace lean` (or `triage`), while `tools/usage-pace` says so. A missing or failing usage-pace runs the agent (fail open, like the trigger). `PACE_CMD` (empty = no check) overrides the tool in tests.
- The call's cost goes into the journal entry as `cost_usd`. A call over its turn or budget cap is stopped by claude; the runner journals `status: "cap hit"` and exits 0 (no cards).
- `STOP-ALL` in the state dir skips the run.

## Output checks (plan decision 8)

The answer is cleaned by the runner: JSON shape check (bad JSON exits 2), titles cut to 100 chars, bodies to 4000, `@mentions` removed, at most 3 cards, labels only `role:ux` and `judgment` (anything else, including `worker-ok` and `manager`, is dropped; the filing phase adds `manager` itself).

## Install and uninstall (phase 10, #1291)

Install: `sh modules/claude/continuous-work/install-continuous-work.sh install` copies `ux-walk.timer` (weekly inbox entry) and `ux-walk-trigger.timer` (hourly trigger) into `~/.config/systemd/user` and enables them. `ux-walk-trigger.service` sets `UX_WALKER_ENABLED=1` and `UX_MAX_CARDS=3`, so the switches below are visible in the unit; change one with `systemctl --user edit ux-walk-trigger.service` (an override; the installer overwrites the unit file).

Uninstall: `install-continuous-work.sh undo` disables and removes all its units, the ux ones included (the plan named `install-role-agents.sh --uninstall`, but that installer does not own the ux units).

Test: `continuous-work/tests/test_install_units.sh` (2i: defaults in the unit).

## Live path and off switches (#1315)

`trigger-role-agent.py ux` runs the walker's own chain, not
`file-role-cards.py`: flows (`check-comms-app-browser --run flows.py`,
into `STATE_DIR/roles/ux/walk`) -> `run-ux-walker-agent.py` on that dir ->
`file-ux-cards.py`, which gets the flow findings plus the agent's cards
(as `judgment`). So key dedupe, `seen.json`, the 30-day memory and the
3-card cap run live. Flows or agent exit 3 is the RAM skip (entries stay,
next tick retries). Other roles are unchanged.

Off switches, in order of reach:

- `STOP-ALL` in the state dir: skips.
- `UX_WALKER_ENABLED=0` (unit env): the trigger logs "UX_WALKER_ENABLED=0;
  skipping" and does nothing (no stamp, entries stay).
- `UX_MAX_CARDS=0`: dry run. The chain runs, `file-ux-cards.py` files
  nothing and the journal gets `ux filer: would file: ...` lines.
  1 to 3 lowers the cap.
- `systemctl --user disable --now ux-walk-trigger.timer`.

Tests: `tests/test_trigger_role_agent.sh`, `tests/test_file_ux_cards.sh`.

## Trigger (phase 9, #1057)

`tools/file-ux-walk-card --weekly` and `--deploy-check` (at 300+ changed
lines) also write one line `{"run_id", "source": "weekly"|"deploy", "time",
"triaged": false}` to `STATE_DIR/roles/ux/inbox.jsonl` (never two waiting
entries of one source; `--dry-run` writes nothing). `trigger-role-agent.py
ux` runs the walker: cooldown 7 days after a weekly entry, 1 day after a
deploy entry, exit 0 and retry on the next tick after a RAM skip (runner exit
3). `ux-walk-trigger.timer` ticks hourly and does nothing until
`roles/ux.md` exists.

## Flows (phase 4, #1132)

`flows.py BASE_URL OUT_DIR` walks the flows of `FLOWS` at 390x844 and
375x667, light and dark. Each step saves `VIEW-MODE-FLOW-STEP.png` and
`.json` (facts.py + layout + look facts) and runs the rule checks;
`OUT_DIR/findings.json` is the input of `file-ux-cards.py`. Finding keys
use `ux:FLOW-STEP:RULE:ELEMENT` (no view or mode), so one problem seen at
four views is one card.

- A missing element (`need(page, SEL)` times out) is a finding
  `ux:FLOW:missing:SEL` and ends that flow; its page is saved as
  `...-missing.png`. A step that fails is retried once first.
- Flows now: `list`, `card`, `ask` (type a reply, send, see it),
  `approve-bar`, `gsu-deck` (swipe up, approve button, close),
  `verify-ok` and `verify-problem` (#1264, phase 5). The decks read
  api/gsu-* and api/issue, which the flow mocks like take-screenshots.py
  does, so nothing is posted. Phase 6 (#1271) adds `schedule` (day = view 24h,
  week, month), `activity`, `your-time` (/stats), `settings`, `new-issue`
  and `help-menu`. A new flow is one entry in `FLOWS`.
- Run: `tools/check-comms-app-browser --run
  modules/claude/role-agents/ux-walker/flows.py DIR` (sample-data app,
  offline container). Exit 0 walked, 2 error, 3 skipped: MemAvailable
  under `CHECK_MIN_MB` (800), checked by the tool and again by flows.py.
- Test: `tests/test_flows.py` (stub page; the real walk needs the
  browser container and was skipped here for RAM).

## Tasks: tasks.py (#3331)

`tasks.py BASE_URL OUT_DIR [SEED]` does what a user came to do, not only page checks. Each task in `TASKS` has a plan, an expected result and `max_clicks`; the run records the actual result, timed steps and taps in `OUT_DIR/notes.jsonl` (one line per task, the audit trail). Findings (`findings.json`, input of `file-ux-cards.py`): a task that cannot finish (`flow`), a step over `TASKS_SLOW_MS` (1500), more taps than `max_clicks`, and a console error during the random walk (25 seeded random taps, posts blocked; the same SEED repeats them). A new task is one new entry in `TASKS`. Tests: `python3 -I tests/test_tasks.py`. The browser run: `tools/check-comms-app-browser --run $F/tasks.py DIR`; not run on the worker host (no Playwright), so the first live run is unproven.
