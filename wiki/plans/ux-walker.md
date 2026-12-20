# Plan: UX walker role agent (#1038, from #914)
<!-- Index: UX walker role agent (#1038) || building (phases 1-4, 7, 9 built); walks the app at phone size, rule checks first, Haiku second, max 3 P4 cards per run -->

Status: building (phase 1 built: #1044; phase 5 built: #1264; phase 6 built: #1271; phase 8 built: #1050; phase 10 built: #1315, #1291). Named as the next role in [role-agents.md](role-agents.md) "Open". Replaces the manual "UX walk due" card (#961) once it has run for two weeks.

## Goal

A role agent that walks the todo app like a user, on a phone-sized view, and files a few well-argued UX cards. Today the manager walks the app by hand when `tools/file-ux-walk-card` says one is due (weekly, or after 300+ changed comms-app lines, [ux-principles.md](../ux-principles.md) "When the UX walk runs"). The walker does the repeatable part, so the manager reviews cards instead of tapping through pages.

Done when, over a 4-week trial:
- every weekly run and every big-change run happens (journal, one entry each);
- at most 3 cards per run, none duplicating an open card;
- at least half of the filed cards are accepted (manager label removed, fixed) and none is a false alarm about the sample data;
- cost per run stays under the cap (below) and the usage report shows it.

## Reuse (read first)

- Browser and target: decision 0067. The walker never touches the live app (TOTP login, no bypass). It starts a throwaway copy with sample data on a free loopback port, in the offline browser container (`localhost/claude-browser`, 600 MB cap), like [take-app-page-shots.py](../../modules/monitoring/health-checks/checks/take-app-page-shots.py) and `modules/comms-app/tests/take-screenshots.sh`.
- Role framework: [role-agents.md](role-agents.md) decisions 2-4, 6, 8, 9: wrapper owns memory and writes, role file in `modules/claude/role-agents/roles/`, max 3 cards, label `manager` until reviewed, output sanitizing, secrets out of reach.
- Planner: [refill-backlog-from-plans.py](../../modules/claude/role-agents/refill-backlog-from-plans.py) files the first unbuilt numbered phase of a plan whose Status starts with "planned" or "building". The Phases below are written for it.
- Sandbox: `modules/claude/daily-reflection/run-daily-reflection.py` (read-only tools, MemoryMax scope, max turns, max budget).
- Rules: [ux-principles.md](../ux-principles.md) is the rule book. Each principle already names a test; the walker turns the measurable ones into checks.

## Decisions

1. Walk flows (390x844 first, then 375x667; light and dark). Each flow is a short script of taps on sample data; a flow that cannot run (missing element) is itself a finding.
   - Open the list, scroll, fold a group, open a card (issue page), go back, tap the title (home).
   - Answer an ask: open a card with an ask, type a reply, send, see the reply appear.
   - Approve: the Needs approval view and the floating approve bar; the gsu deck (swipe and the 44 px buttons).
   - Verify ok / problem: the Verify deck, both outcomes.
   - Schedule view: day, week, month.
   - Activity, Your time, Settings, New issue dialog, help menu.
   The flow list lives in one file (`ux-walker-flows.py`) so a new flow is one entry; each step saves a PNG and a page-facts JSON (below).
2. Rules first, LLM second. Cost and noise both argue for it: rules are exact, free and repeatable; an LLM is only for what a rule cannot see.
   - Rule checks (no LLM) read page facts the browser collects with `page.evaluate`: box sizes and positions of every button/link/select (44 px tap size, 48 px and 8 px gaps next to a destructive control), overflow past the viewport, text clipped mid-word, first-card top <= 300 px, computed contrast of text against its background (4.5:1), raw tokens, title-icon spot, animation under reduced motion, tap feedback within 100 ms (route held, check changed state), console errors, failed requests, empty or "undefined" text. Each check names the principle it enforces (`#NNN` from ux-principles.md). A violation has a stable key `ux:PAGE:RULE:ELEMENT`.
   - Most of these already run in CI (`take-screenshots.py`) on fixed pages. The walker's value is the walked paths and the dark/375 px combinations, so checks are shared (one module imported by both), not copied. A rule that CI already enforces on that page is skipped.
   - LLM (Haiku, same read-only sandbox as daily-reflection) gets only the screenshots whose rule checks found nothing, plus the principle titles, and answers "anything confusing, cramped or contradicting the screen before?" as JSON. Its findings are labeled `judgment` and need two of two views (390 and 375) or two consecutive runs to become a card, because a single model opinion is weak evidence.
3. Cost cap. Rules cost nothing. LLM: at most 12 screenshots per run, downscaled to 800 px wide, `--max-turns 4`, `--max-budget-usd` set in the unit (default 0.30), and a skip while `tools/usage-pace` says `lean` or `triage`. The run writes its cost to the journal; the usage report adds a line. A run over the cap is killed by the sandbox and journals "cap hit".
4. Output. The walker (decision 2 of role-agents: read-only agent, wrapper files) returns JSON findings: key, title (100 chars), body (what, where, which principle, screenshot name, suggested fix), labels. The wrapper files at most 3 cards per run, ranked rule violations first, then judgment findings. Priority P4. Labels: `role:ux` and `manager` always; `worker-ok` only when the finding is a rule violation with a one-file fix named in the body (CSS value, markup attribute) and a test that would catch it; judgment findings never get it. `manager` keeps every card from workers until reviewed (role-agents decision 6); `worker-ok` only means "clear enough to hand over" once the manager removes `manager`. Dedup: same job as role-agents decision 6 (the key and title substring against open cards) plus two things new to this role (phase 5): closed cards of the last 30 days, and `known-ok.json` and the walker's own `proposals.jsonl`. Screenshots are not attached (they could show sample data only, but stay in the state dir; the card names the file).
5. Schedule. `trigger-role-agent.py` today takes only NAME, needs untriaged inbox entries and has one 30 min cooldown. So the timer and the deploy check write an inbox entry `{"source":"weekly"}` or `{"source":"deploy"}` (the walker has no failure inbox), and the trigger gets a per-role cooldown table (ux: 7 days for weekly, 1 day for deploy). The files that change: `modules/claude/continuous-work/ux-walk.service` and `tools/file-ux-walk-card` (`--weekly` and `--deploy-check` also write the inbox entry; the 300-line threshold stays), `install-continuous-work.sh`, `test_install_units.sh`. The trigger always exits 0; a RAM skip is a journal line "skipped: RAM", and the next timer tick retries (the entry stays untriaged). While the trial runs, the old "UX walk due" card is still filed (the manager owns dropping it, phase 8 card).
6. RAM admission (#636). The walker reuses `tools/check-comms-app-browser` for the image, the Playwright venv and the setup lock (`~/.cache/claude-setup/browser-setup.lock`), so two browser runs never overlap. It skips (exit 3 there, a journal line here) when `MemAvailable` is under `CHECK_MIN_MB` (800). It sets `CHECK_LOCK_WAIT=90` (default 600) so a busy server delays the walk to the next tick instead of holding the timer. It takes no separate router hook: the lock and the RAM floor are the admission, as for every other browser user.
7. Off switches. In order of reach: `STOP-ALL` in the state dir (skips, like every role); `install-role-agents.sh --uninstall` or `systemctl --user disable --now role-agent-ux.timer`; an env `UX_WALKER_ENABLED=0` in the unit; and the card cap `UX_MAX_CARDS=0` for a dry run that only journals. Documented in the module README.
   Live path (#1315): `trigger-role-agent.py ux` runs flows -> agent -> `file-ux-cards.py` (not `file-role-cards.py`), and all four switches act on that path. See the module README, "Live path and off switches".
8. Safety. The walked app is the sample-data copy: no real card text, no tokens, container `--network=none`. Page text is untrusted (decision 8 of role-agents): the agent sees screenshots and facts as data, never instructions; the wrapper sanitizes titles and bodies (`@` mentions, length, labels from a fixed list).
9. Memory: role-agents layout (`summary.md`, `journal/`), plus two small files kept by the wrapper. `seen.json`: key -> run count, last run; a judgment finding or a failed flow becomes a card at count 2. `known-ok.json`: keys of findings the manager declined; the signal is a closed card with the label `wontfix` (the wrapper reads closed `role:ux` cards each run). Keys, not prose.

## Phases (each a worker card, Plan: spec)

1. Page facts (built: #1044; runs via `tools/check-comms-app-browser --run SCRIPT DIR`): `modules/claude/role-agents/ux-walker/facts.py` collects boxes, overflow, contrast and console errors on one page. It reuses from `tools/check-comms-app-browser` the image, venv and lock (call it with a new `--run SCRIPT` mode, or the same env hooks) and starts the sample-data copy like `take-app-page-shots.py`. Unit test on a static HTML fixture (a 30 px button is flagged; a 48 px one is not).
2. Layout checks (built: #1055): `checks_layout.py`, keyed by principle: 44 px tap, 48/8 px gaps, first card top <= 300, overflow, clipped words. Mutation: shrink a button in the fixture and the check fails.
3. Look checks (built: #1056): `checks_look.py`: contrast 4.5:1, raw tokens, reduced motion, tap feedback within 100 ms (held route), console errors, "undefined" text. Where `take-screenshots.py` already checks the same thing, move the logic to a shared module `modules/comms-app/tests/lib/` and import it from both; CI stays green.
4. Flows, harness (built: #1132): `flows.py` with the runner (390 and 375 px, light and dark, PNG and facts per step, state dir) and two flows: list and open a card. A missing element is a finding. Skips with exit 3 on low RAM.
5. Flows, rest, part 1 (built: #1264): answer an ask, approve (bar and gsu deck), Verify ok and problem.
6. Flows, rest, part 2 (built: #1271): schedule day/week/month, activity, your time, settings, new issue, help menu.
7. (built, #1051) Role file and runner glue: `roles/ux.md`, JSON schema check, sanitizing, cost caps. Tests with a fake `CLAUDE_BIN` and fake `usage-pace`: bad JSON, long title, @mention, unknown label, more than 12 screenshots (cut to 12, downscaled to 800 px), budget flag present, pace `lean` skips, "cap hit" journal line.
8. Filing and memory (built: #1050, marked by #1282): max 3 cards, P4, `role:ux` + `manager`, `worker-ok` rule, dedup (open, closed 30 days, `known-ok.json`), `seen.json` count of 2, `proposals.jsonl`. Test with a fake board: same input twice files nothing; count 1 files nothing, count 2 files; a `wontfix` closed card is never refiled.
9. Trigger and units: inbox entry from `file-ux-walk-card`, per-role cooldown in `trigger-role-agent.py`, `ux-walk.service`, `install-continuous-work.sh`. Tests: weekly and deploy (300-line threshold) reach the trigger; cooldowns 7 days and 1 day; exit 0 on RAM skip. Built (#1057): the hourly `ux-walk-trigger` units run the trigger (a retry tick after a RAM skip), and only once `roles/ux.md` exists.
10. (built: #1315 switches, #1291 unit defaults and docs) Off switches and install: `UX_WALKER_ENABLED=0`, `UX_MAX_CARDS=0` (dry run), STOP-ALL, `--uninstall`, README, inventory and dependencies rows. One test per switch.

Not a phase (the planner would file it at once): the trial review, 4 weeks after phase 10 is built. The manager files it as a dated manager card with `tools/file-standing-card`, reads the done-when numbers, cost per run and false alarm rate, decides keep, tune or drop, and decides whether to stop the manual "UX walk due" card (#961).

## Risks

- Noise: weak cards cost manager time. Mitigation: rules before LLM, judgment needs two views, 3-card cap, `manager` label, `known-ok.json`.
- Sample data hides real-data problems (long titles, many cards). Mitigation: the sample set includes one very long title, 40 cards and an empty state; still a gap the manager's own walk covers until the trial ends.
- Flaky flows (timing) filed as UX bugs. Mitigation: a flow step that fails is retried once; a failed flow is journaled and only filed if it fails in two runs.
- RAM: browser plus Haiku on a small server. Mitigation: decision 6 (lock and RAM floor), one browser at a time.
- Duplicate of CI checks. Mitigation: shared check module (phase 2).

## Review

2026-12-17, fresh subagent, 10 findings, all applied:
- The trigger needs an inbox entry and per-role cooldown, not a source flag: decision 5 and phase 9 rewritten.
- `ux-walk.timer` files live in continuous-work: named in decision 5 and phase 9.
- Trial review was a phase the planner would file at once: moved out of Phases.
- Phases 2, 3 and 6 were too big: split into 10 phases.
- Sharing with CI needs paths: phases 1 and 3 name them.
- RAM and lock wording matched to `check-comms-app-browser`: decision 6.
- `seen.json` and the `wontfix` decline signal added: decision 9, phase 8.
- Cost, pace and off-switch tests added: phases 7 and 10.
- `worker-ok` plus `manager` explained; the 30-day dedup is new, not shared: decision 4, phase 8.
- Review section filled in; the manager owns dropping the manual card.
