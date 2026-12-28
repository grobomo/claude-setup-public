# Plan: the planner makes all P0 cards; a gate stops the manager writing them (#1728)
<!-- Index: Plan: auto P0 cards from feeds + manager Plan gate (#1728) || item 7230, decision 0233 -->

Status: decided (decision 0233); its cards go on #1728 as one P0 Plan, so the backlog planner must not file these phases (it skips the word "decided"). Decision: [0233](../decisions/0233-planner-feeds-and-manager-plan-gate.md).

## Why
The user, 2026-12-26 on #1728: "the manager is still doing the work and not delegating it to workers. Manager you need to build a gate for yourself to block work and remind you to delegate and check results instead. Also there seems to be a lack of P0 cards for workers to work. Building an automated system to make and assign P0 cards and monitoring that system should be your top priority".

Measured the same day:
- Of the newest 60 `p0-of-1728` cards, 27 came from manager Plans and 19 from planner drafts.
- The top idle cause is p0-standby/none-startable, about 660 min per 3 h window across the fleet (session facts).
- The planner (`modules/runner/start-planner-run`, #2266) reads only the master plan steps (`modules/runner/planner-brief.md`). It often logs "nothing to post: every step has code on main or an open card" while real P0 work exists.
- Its read-only model run has no shell, so it cannot cite evidence. The claim gate (#1607) refused one of its posts.
- It posts at most 3 items once per 30 min.
- The real work the manager finds by hand comes from other places: pain cases, failed jobs, failed live checks, red CI on main, open automated cards (health, leak scan, "Live check failed"), and review follow-ups.

## Design
The user added (item 7235, #1728): "the planner basically needs to be you in automated form. Review your ow transcripts when you do planning work, break the work into steps, and build automation for the planner to mimic your work and raise pains as needed. It should run as an opus level with max thinking, and analyze all available information and chat history before deciding the plan."

The flow, one planner run:

    feeds -> kept file
          -> planner (Opus, max)
          -> "[L4 planner] Plan:"
          -> split files or adopts
          -> router assigns

1. Feeds (code, no model). Each tick, `collect-planner-feeds` writes one kept file (tools/keep-output style). Each item gets a stable key, a one-line fact and its source. Feeds:
   - the master plan steps (as today);
   - open automated cards outside the P0 (Queued, no `p0-of-N`): health, leak scan, "Live check failed", UX check failed, role and pain cards;
   - user units and clock jobs that failed in the last 24 h, with a count each;
   - the newest pain pass: "would raise" lines and open cases;
   - main CI runs that failed on the newest head;
   - open delegate lines (item 2).
   The collector drops what a worker cannot start: blocked cards, label `manager` without a `role:` label, cards in Waiting on user, Pending approval or Verify. Role cards keep their place: `file-role-cards.py` labels every role card `manager` (`labels = [f"role:{name}", "manager"]`). A key that got a card stays out for 24 h (cooldown), so one failing unit does not make a card each tick.
2. Delegate lines. `tools/delegate "TEXT" [--evidence PATH]...` appends one line (key, time, text, evidence) to `STATE_DIR/delegate.jsonl`. It is the manager's only way to ask for P0 work. A line is done when a card names its key.
3. Playbook (how I plan, written down). `extract-planning-turns` (new code) takes transcript files as arguments (the manager's session JSONL files under `~/.claude/projects/`), finds each turn that posted a manager "Plan:" on the P0 card, and prints the tool steps before it (files read, commands, checks) and the posted Plan, scrubbed by `tools/scan-for-private-data.py` (deny-list, #51): a line with a hit is dropped. I run it on my own transcripts (one command) and attach the digest to the card, since workers cannot read my home folder. A worker distils that digest into `modules/runner/planner-playbook.md`: my steps, in order, with the checks I run and the card format (Files, Why with quotes and evidence, Do, Check with a mutation, Undo).
4. Planner (me, automated). `start-planner-run` runs `claude -p --model opus --effort max`, still read-only (Read, Grep, Glob). In `dontAsk` mode, Read outside the repo is denied, so it passes `--add-dir` for the memory and feed folders (as `modules/claude/role-agents/run-role-agent.py:353` does), plus `--strict-mcp-config` and `--setting-sources ""` so it loads no global hooks or settings (as `modules/review-agent/brief-manager-pr:248` does).
   - It reads: the feed file, the playbook, #1728 and the newest user items (chat history), my memory files and both CLAUDE.md files, and the lessons and decisions indexes.
   - It drafts as many items as workers wait for: standby + spare - supply, at most 8. `MAX_ITEMS` (now 3), the brief (now 5) and `render` change together; the split's card cap is checked for 8.
   - The window drops to 15 min. Opus at max effort costs more, so it still runs only when starved, and each run logs its tokens.
   - The feed key is the `step`, and the key goes in the card title. `pick()` matches on `step` (start-planner-run:97-109), so that dedup keeps working (lesson 988).
   - The post cites the feed file as evidence, so the claim gate can open it.
   - "adopt #N": code accepts it only if N is an adoptable key in this tick's feed file. The split (not the model) adds `p0-of-1728`, and only to a Queued card that has no `p0-of-` label.
   - It may also return pain lines (kind, fact, feed key). Code writes them to a pain input file that a new sensor reads (an `INPUT_FILES` row, modules/pain/verify.py:33).
   - Before posting, code runs `tools/scan-for-private-data.py` on the text (the planner reads memories that hold names and hosts) and drops the post on a hit.
   - Every tick appends one result line (posted N, adopted N, skipped why) to a tick log.
5. Gate on the manager (PreToolUse hook `deny-pipeline-actions.py`, which already refuses `board add --label worker-ok`, #1597). In the manager session it also refuses:
   - `tools/secretary say` on a `p0-of-` parent card when the text, inline or in the `-F` file, has a "Plan: card" line;
   - `secretary say --as` with any speaker but `claude` (the manager's own; `tools/secretary:1967` allows claude, router and Ln);
   - `board add` with a `p0-of-` label;
   - `gh pr create` or `git push` when the branch changes files outside `wiki/` (builds are worker work, decision 0123).
   Scope: the hook is global (installed by `modules/claude/continuous-work/install-continuous-work.sh:100`) and reads only the command, so the new rules check that the session is the manager's (a role or env test, tested with a worker-shaped parent, lesson 483). Hooks see only the Bash command text: scripts such as `start-planner-run`, `route-*` and timers call `git push` and `--as` in subprocesses and are not touched; a test shows that.
   The refusal says: "Delegate: tools/delegate 'TEXT' --evidence PATH; then check results (PRs, live checks)". Break-glass works as today (reason + expiry, max 4 h, logged). Every refusal and break-glass use is counted. The Stop hook adds one reminder line: open delegate lines, and worker PRs waiting on my review.
6. Monitoring.
   - Session facts get one line from the tick log: P0 cards in 24 h (planner / manager / adopted), open delegate lines and the oldest one's age, the planner's last result, starved minutes, gate refusals.
   - A pain sensor `planner_starved` (a new `INPUT_FILES` row in modules/pain/verify.py and its producer in `tools/fill-pain-inputs`) fires when a worker sat p0-standby with nothing startable for over 30 min and the tick log shows no post in that time.

## Not doing
- No model with write or shell rights. The planner reads private files (memories, transcripts digest), but it posts only to the private comms repo, through code, and board text cannot make it run anything.
- No change to the router's P0-only rule (#544: idle workers get P0 sub-cards, never a release). Adopting an automated card is how P1 bleeding reaches workers.
- The old backlog planner (`refill-backlog-from-plans.py`) is not touched.
- No daily update numbers yet; session facts first.

## Later (not a phase yet)
The user, items 7238 and 7240 (#1728, brainstorming): "Eventually we will convert the manager role to an on-demand service similarly, so your essence is preserved across sessions but it will generally be one session per task. ... Maybe we would have one long running session on low sonnet model to monitor everything and call manager processes as needed." and "Like a SOC worker". This plan is the first step: the playbook and memories move my methods into runs a script starts. A plan of its own comes after phase 3 is live, with the rule 7 check first (one monitor session vs per-task runs).

## Order and risk
- The gate (5) lands last, after 1, 2 and 4 are live and the planner has filed cards from a feed other than the master plan. Before that, a gate would stop all P0 card flow.
- A planner bug with no cap on a run can flood the P0. The split's dedup on keys and the 8-item cap bound one run; the tick log shows it fast.
- Undo: revert each PR. Adopted cards are listed in the tick log, so their `p0-of-1728` label can be removed. Removing the gate's rule (or a break-glass flag) restores today's flow.

## Community and prior art (rule 7)
Community opinion (Reddit, through the quarantined reader, not official docs):
- Keep hooks for a few hard invariants; use a hook only when a behaviour repeats; a written rule alone is only a preference the model can reinterpret (r/ClaudeAI, 2026-12-26 summary).
- Turning failures into tasks needs the raw exit code and full output, because filtered output hides failures (r/ClaudeCode).
- Stack Overflow and Server Fault could not be checked: my web tools are refused by those sites.

GitHub and the web:
- The common pattern for "failure -> issue" is to match a stable key (workflow name or label) against open issues, then comment instead of filing a twin (GitHub docs, "using the GitHub CLI on a runner"; scientific-python/issue-from-pytest-log).
- Agent orchestrators feed CI failures back to agents (ComposioHQ/agent-orchestrator, jonwiggins/optio). autocode builds one work queue from issues, coverage gaps and reviews (ajsai47/autocode).
- None found that fits our board, claim gate and split. So we extend our own planner, not adopt a tool (rule 6 would apply to any adoption).

Sources:
- https://docs.github.com/en/enterprise-server@3.9/actions/examples/using-the-github-cli-on-a-runner
- https://github.com/scientific-python/issue-from-pytest-log
- https://github.com/ComposioHQ/agent-orchestrator
- https://github.com/jonwiggins/optio
- https://github.com/ajsai47/autocode
- https://dev.to/rulestack/claude-code-subagents-when-to-delegate-and-when-a-rule-or-hook-is-enough-ajn

## Phases
1. Feed collector and delegate lines: `collect-planner-feeds` writes one kept file of keyed, startable items from the 6 feeds, with a 24 h cooldown; `tools/delegate` writes delegate lines (design 1, 2).
2. Playbook: `extract-planning-turns FILE...` prints, for each manager "Plan:" post on a `p0-of-` parent, the tool steps before it and the post, deny-list scrubbed; tested on a fixture JSONL. Then I run it and a worker writes `modules/runner/planner-playbook.md` from the attached digest (design 3).
3. Planner reads everything: Opus at max effort, reads the feeds, playbook, chat history, memories and indexes; item count to the need, a per-run item cap, key as step and in the title, feed file as evidence, tick log, pain lines (design 4). After 1 and 2.
4. Split adopts: a checked "adopt #N" labels open card N `p0-of-1728`, no twin (design 4). After 3.
5. Monitoring: session facts line from the tick log, pain sensor `planner_starved` with its producer (design 6). After 3.
6. Manager gate in `deny-pipeline-actions.py`, manager sessions only, with counts and the Stop hook reminder; a test runs the refusal's `tools/delegate` command (design 5). After 3 and 4 are live and verified.

Note (decision 0247): the slow clock lane is not a pacing or window rule for the planner; a run is bounded by its item cap and dedup, not by a time window.
