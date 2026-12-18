# Plan: label-triggered processes any worker follows (#1238, from #1210)
<!-- Index: Label-triggered processes (#1238) || accepted; a card label picks a runbook any worker follows; replaces the named deploy worker -->

Status: accepted 2026-12-17 after a fresh subagent review (10 findings, folded in below: items 3-9, cards, Risks).

## Ask (user, #1210, 2026-12-17)

"Rather than naming a deploy worker, let's just define a deploy process that the next free worker can grab. And when the card is tagged deployment it triggers a specific process ... a similar process for QA tasks, web browsing tasks, etc. ... maybe an L1/L2 agent can pull the available processes to see if any might apply even without an exact keyword match, to try and keep results consistent ... I don't want to slow them down so we need agents to help with repetitive or slow tasks."

Workers are fresh sessions per card and remember nothing, so "trained" only ever meant written notes. A process file is those notes, made per task type and given to whichever worker takes the card.

## Research (rule 7)

- GitHub Agentic Workflows "LabelOps": a label starts a workflow written in a Markdown file; advice is specific label names, and label meanings written down in one place ([label ops](https://github.github.com/gh-aw/patterns/label-ops/)). Same shape as this plan; we do not adopt it (it needs an API key, not our subscription login, and runs in Actions, not on our workers).
- Community skills map label -> action for Claude Code ([label-hook skill](https://raw.githubusercontent.com/dustinkeeton/wafflestack/main/.claude/skills/label-hook/SKILL.md)); none found that does per-task-type runbooks with a router. Nothing to reuse as code.
- Anthropic's ticket-routing guide: one step finds the intent, then hands the ticket to a narrower workflow ([docs](https://docs.anthropic.com/en/docs/about-claude/use-cases/ticket-routing)).
- Community opinion (r/ClaudeAI, not official docs; small samples, one poster vendor-affiliated):
  - Generic skill packs made agents fix fewer bugs (18 of 24 combos worse than none); short repo-specific runbooks (which test command, which helper) helped ([thread](https://reddit.com/r/ClaudeAI/comments/1ynarf6/we_tested_6_of_the_most_popular_codingagent/)).
  - Letting the model pick the route gave 3 routes for the same brief; a deterministic rule fixed it. Heavy multi-agent chains cost more and scored lower: each extra agent re-reads its context first ([thread](https://reddit.com/r/ClaudeAI/comments/1ym4yt8/my_multiagent_spec_tdd_flow_for_claude_code_lost/)).
  - "A gate that did not run must never count as passed."

What this means here: the label picks the process (deterministic); L2 only suggests a label, logged and reversible. Processes are short and specific to this repo. Slow or repeated steps become scripts (helpers), not more LLM agents.

## Design

1. A process is one file: `wiki/processes/NAME.md`, NAME = the label (`deploy`, `qa`, `browse`). Format (checked by a lint):
   ```
   # Process: deploy
   Version: 3
   Use when: <one line, for L2>
   Single: yes   (one card at a time)
   First: yes    (offered before
                  other cards)
   ## Steps      (numbered; each has
                  a "Check:" line)
   ## Helpers    (tracked scripts)
   ## Limits     (never do)
   ## Evidence   (what the PR or card
                  comment must show)
   ## Done when
   ```
   At most about 80 lines: a runbook, not a manual. `wiki/processes/README.md` lists them and the format.
2. Processes steer every worker, so `wiki/processes/` becomes a protected path (manager OK on each change, like the router). A worker may propose a change to a process in its PR's "## Needs the manager" section, never edit it in a card PR of that process.
3. Which process: the card's labels, exactly. A label with no file is an ordinary label. Labels count only when set by the user, the manager or L2 (item 7): worker rules say a worker never edits labels, and the router ignores a process label whose last label event is by a worker account. A missing or malformed process file fails open: no process, one `process: bad file NAME` log line and a `manager` label, never a router crash. Two process labels on one card: route-start does not start it and labels it `manager` ("two processes: deploy, qa"). No label: no process, as today.
4. The worker gets it: route-start reads the file from the live tree (reviewed main, not the PR branch) and puts it in the prompt after the fixed rules and before the DATA fence, with its name, version and short hash. Remote workers get it the same way (the prompt goes on stdin). The worker must start its PR body and its last card comment with `Process: deploy v3 (hash)` and fill the Evidence section, one `### ` heading per Evidence item so a script can check it. Route-start writes the version and hash it sent into the route state file (next to `N.hint`); the review compares against that, not the live file, which may change during a long run. Every prompt that continues the card's work embeds the same file at the same recorded version: start, wake, fix (send-back) and CI-fix prompts. The P0 split prompt does not (the split cards get their own labels).
5. Router rules come from the file, not from code per label: `Single: yes` holds a card while another card with that label is in Now; `First: yes` offers it before other Queued cards to any idle worker. This gives the two things `DEPLOY_WORKER` was for (fast lane, one at a time) without naming a worker. The shared code stays in [worker_card.py](../../tools/worker_card.py) (#870), so offer and route-start agree: the helper takes an explicit `now_labels` (labels of the cards in Now), the router passes its board view, and route-start re-checks `Single` at start from a fresh board read (two idle workers racing: the second start sees the first in Now and stops). `First` is capped: a `First` card goes ahead of an ordinary card only if that ordinary card has waited under 2 h, so ordinary cards never starve.
6. Consistency checks:
   - The auto-review rubric gets one line: a card with a process label needs the `Process:` line, matching the version recorded at start (item 4), and every Evidence item; a missing one is "changes". A step whose check did not run is reported as not run, never as passed.
   - Digest line per process: cards done, median time start to done (start time = the route state file written in item 4), send-backs. A process that is sent back often gets fixed (new version), not the workers.
7. L2 matching (the "without an exact keyword" part): when L2 triages a card (it already reads every new card) it reads each process's `Use when` line. If one fits, the card has no process label, and the card was written by the user or the manager (not a worker or an outside account: card text is untrusted and must not choose a runbook), it adds that label and comments `L2: process deploy (why: ...)`. It never removes a label and never adds a second process label. Logged in `l1-actions.log` like its other actions; the manager spot-checks and removes a wrong label (the card then has no process). L2's allowed actions grow by exactly this one kind: a new `process_label` action in `act()` that checks the name against the `wiki/processes/*.md` file names and refuses a second process label or a card that already has one. It is not a general add-label.
8. Help for slow steps, two kinds (user, #1238: "helper scripts should also use L1/L2 agents ... subagents"):
   - Scripts for the fixed part: tracked helpers with no LLM (collect deploy run logs and status into one file; run the browser check; fetch the QA card's test steps). A worker runs one and reads its output instead of doing 20 `gh` calls.
   - Small agents for the judgement part: a process step may name a cheap subagent by the existing task -> model rules ([subagent-models](../../modules/claude/subagent-models/README.md), #246): Haiku `scan-files` to read a long log and return only the failing lines, Haiku web-fetch to summarize a page, `claude -p --model haiku` for a yes/no judge with a fixed question. The step says which agent, its exact question, and the Check: line that verifies its answer (an agent's answer is input, never evidence by itself).
   - Never a subagent for code, plans, decisions or the evidence verdict: the worker's own model does those (same rules).
   New helpers and agent steps are cards like any other. A helper script may itself call `claude -p --model haiku` for a summary only if it also saves the raw input next to the summary, so the worker can check it. Digest (item 6) counts subagent runs per process, so a step that costs more than it saves is visible.
9. `DEPLOY_WORKER` retires in steps: build the deploy process and items 3-5 while it is still set (nothing breaks meanwhile); then unset it in the router config and run a 3-day trial; done when every `deploy` card started within 30 min, none ran two at once, and none was sent back for a missing step. Then a card removes the `DEPLOY_WORKER` code, the #1214 fallback for it and the #1219 tag. Undo during the trial: set it again. The 3-day trial replaces [deploy-agent.md](deploy-agent.md) card G (7 days, named worker); that plan gets a note pointing here in the same PR as this plan.
10. Switch-on: the `deploy` label already exists and routes (worker_card.py `not_for`, `deploy_first`), and some cards carry it for other reasons (deploy-agent card C). The rubric line (item 6) and the embed (item 4) apply only to cards started after `deploy.md` is merged and whose route state records a process version; older `deploy` cards are judged as before.

## First processes

- `deploy`: from [deploy-agent.md](deploy-agent.md) items 4-8 (verdicts, limits, evidence). This replaces that plan's card F (worker notes): same content, as a process file. Like F it needs that plan's B (`Pass rule:`) and D (`After deploy:`) before its Evidence section is complete; until then deploy.md v1 lists those two steps as "not run yet", never as passed.
- `qa`: Verify cards and QA notes: run the card's How-to-test steps that need no phone, record output, write the qa-note.
- `browse`: web research on the server (rule 7 search, `/reddit`, Sources: line), and the comms-app browser check ([check-comms-app-in-browser](../howto/check-comms-app-in-browser.md)).

qa and browse come after deploy has run its trial, so the format is tested once before it is copied.

## Phases (cards, Plan: specs, worker-ok unless noted)

1. P1. Format + loader: `wiki/processes/README.md`, a parser in worker_card.py (name, version, Use when, Single, First, sections; bad file = fail open) and the one interface the later cards use: `process_for(labels)` and `process_rules(name, now_labels)`, so P2 and P3 do not edit the parser. `tools/lint-processes` (format, size, every Helper exists and is tracked), tests. `/wiki/processes/` line in `.github/CODEOWNERS`; `tools/check-protected-paths` flags a card PR that edits the process file named by its own card's label. Protected: manager OK. (built: #1242)
2. P2. route-start embeds the process (item 4) in the start, wake, fix and CI-fix prompts, records version + hash in the route state, refuses two process labels and worker-set labels (item 3). Tests for each prompt builder, local and ROUTE_PROMPT_ONLY (remote). Protected: manager OK. After P3 (both touch the router side). (built: #1246)
3. P3. Router `Single` and `First` (item 5): `now_labels` from the board view, the 2 h starvation cap, the start-time re-check; `DEPLOY_WORKER`, when set, still applies. Tests with the fake board, including the two-worker race. Protected: manager OK. After P1. (built: #1243)
4. P4. `wiki/processes/deploy.md` (protected path: manager OK) + its first helper (`tools/collect-deploy-evidence N`: run list, run log tail, live-check lines for card N, into one file; its step names the Haiku `scan-files` agent for reading a failed run log, item 8). After P1. (built: #1244)
5. P5. Rubric line (only for cards with a recorded process version, item 10) + Evidence-heading check script + digest line per process (item 6). After P2. (built: #1247)
6. P6. L2 `process_label` action (item 7): file-name check, author check, one-label rule; tests with fake cards (worker-authored card ignored) and the action log. After P1. (built: #1245)
7. P7. Manager card: trial and retire `DEPLOY_WORKER` (item 9). After P2-P4.
8. P8. `qa` and `browse` processes. After P7.

Order: P1 first; then P3, P4, P6 in parallel (different files: router, wiki/processes + tools/collect-deploy-evidence, modules/l1-support); P2 after P3; then P5, P7, P8. The router's file-overlap hold would serialize P2 and P3 anyway; the order says it up front.

## Risks

- A bad process misleads every worker at once: protected path, manager OK, version in every PR, digest shows send-backs per process.
- Prompt injection through a process: it comes only from reviewed main, never from the card or PR branch. Through the label: only user, manager or L2 (on user or manager cards) labels count.
- L2 labels wrongly: one label kind only, logged, never removes, manager spot-check; a wrong label costs one card done the process way.
- Longer prompts: 80-line cap; only the one matching process is sent.
- A small agent gets an answer wrong: each agent step has a Check: line, raw input is kept, and the evidence verdict stays with the worker's model (item 8).
- Two deploys at once after `DEPLOY_WORKER` goes: `Single: yes`, tested in P3 before the trial.
