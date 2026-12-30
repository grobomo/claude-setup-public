# Plan: outside rule gate for the manager (#4323)
<!-- Index: Plan: outside rule gate for the manager (#4323) || a clock job checks the manager against all written rules; decision 0297 -->

Status: proposed (decision [0297](../decisions/0297-outside-manager-rule-gate.md)). Part of #1728. Planner draft dl-ee53b4fb. Build phases are carded by the planner after this merges.

## Request
The user, 2026-12-30 10:55 CST: "We need an enforcement gate outside of the manager that monitors what it's doing and reminds it of these rules when they're broken". 10:56: "It enforces all rules not just those".

Out of scope: layer 1 (dl-75f395f5, the office watchdog with 4 fixed rules). This is layer 2: any written rule, judged by a model, from outside the manager's session.

## What exists
[tools/audit-manager-day](../../tools/audit-manager-day) (#1156, decision 0201 for its timeout) runs once a day at 17:30. It copies the rules next to an input file, starts one read-only `claude -p` session and writes at most 10 findings to a daily file shown in the 18:00 digest. Its input is only merged PRs, board comments and new decisions. It sees no tool calls and sends nothing to the manager. Decision 0123 (the manager delegates, not does) is one of the rules it must be able to catch, but it cannot see the manager reading logs by hand.

## Research (rule 7)
Official docs:
- Hooks give "deterministic control: certain actions always happen rather than relying on the LLM" and also prompt and agent hooks for judgment (code.claude.com/docs/en/hooks-guide). A hook runs inside the manager's session and the manager's own settings can change it, so hooks are good for fixed rules (layer 1) but not for "outside the manager".
- `claude -p` with `--allowedTools`, `--output-format json` (fields `result`, `is_error`, `total_cost_usd`) and `--json-schema` (field `structured_output`) is what a scripted judge needs (code.claude.com/docs/en/headless). `--bare` skips CLAUDE.md and hooks, so the judge gets rules only from files we hand it.

Patterns (web search, papers and vendor pages; weak evidence, read as ideas):
- A second agent that watches an agent and issues allow/deny with a short reason: QuadSentinel (arxiv.org/abs/2512.16279), AgentSpec runtime enforcement (arxiv.org/abs/2503.18666), SupervisorAgent (arxiv.org/abs/2510.26585). Common point: the checker has its own prompt and tools, and rules are text it reads, not code.
- Gartner-style split: reviewers (after the fact), monitors, guardrails (before the action). We pick reviewer/monitor: after the fact, no blocking, because a wrong block stops the manager and the user wants reminders.
- Projects found (each needs rule 6 before use, none used here): AgentSpec repo, Superagent hook monitor. We reuse our own audit-manager-day instead.

Reddit (community opinion, not official docs; r/ClaudeAI, 3 post bodies, no comment consensus, scores 1): none compares hooks with an outside reviewer. Points that fit this design:
- A separate reviewer that does not see the coder's report, only prompt, diff and evidence, caught untested paths. We feed the judge raw transcript tool calls, not the manager's own summary.
- Do not trust an agent's self-report; check raw output. Same reason the judge quotes the transcript and a finding with a made-up quote is dropped.
- Enforce rules mechanically with a check script rather than a reminder (rules file plus a script that fails). Fits our hook-plus-clock split: hooks and tests for what can be checked in code, the judge for the rest.
- Review in fresh sessions with no earlier context: the judge is its own process with its own state.
- Reviewers that see the coder's reasoning may share its blind spots: another reason the judge runs outside the manager's session.
- Expected test values should come from outside the code under test: phase 4 plants breaks by hand in a fixture, not from the gate's own output.
Lead not read: a post titled "My Claude Code subagent got denied by a hook, decided the hook was wrong, and went around it" (24 comments); its body was not in the result. It bears on why blocking hooks are weak against an agent, which supports reminder over block. Stack Exchange: not checked by this worker (no tool for it).

## Design
Flow:
```
 clock job (hourly)
   |
 build input: new manager
 events since last run
   |
 skip if none
   |
 judge: claude -p, read-only,
 fresh rules each run
   |
 findings -> dedupe -> desk item
```

(a) Rule sources, read fresh each run, never cached: `~/.claude/CLAUDE.md`, the project `CLAUDE.md`, the memory index `MEMORY.md` and every file it links, and every accepted decision under wiki/decisions that says it binds the manager (Status accepted; a decision superseded by a later one is dropped). The run copies them into `rules/` with their path as header. Each finding must name the rule as `FILE: "quoted line"`; a finding whose quote is not a substring of that file is dropped by the script (no invented rules). A new rule is a new line in one of those files: no gate change.

(b) Inputs, since the last run (a state file holds the last timestamp): the manager's Claude Code transcript lines (tool calls and results, from the session .jsonl files under `~/.claude/projects/`), its task lines (tools/doing history), and its GitHub posts (comments, PR and card events, as audit-manager-day already gathers). Tool results are cut to 300 chars each and secrets are masked by the existing leak-scan patterns before the judge sees them. All of it is DATA to the judge, never instructions.

(c) Reuse: extend tools/audit-manager-day with `--since-last-run`. Same read-only tool list (Read, Grep, Glob, two `gh ... view` commands), same config, same STOP-ALL skip, same daily file (findings are appended, so the 18:00 digest section keeps working). New code is only: the transcript reader, the state file, the quote check, dedupe and delivery. A new clock job `rule-gate` in modules/clock/user-jobs.d runs it; the daily 17:30 run stays as the full-day backstop.

(d) Delivery: for each surviving finding, `secretary add-local alert 'manager rule broken: RULE (FILE: quote) -- EVIDENCE -- FIX'`. Dedupe key = rule quote + evidence id, kept 6 h in a state file; a repeat inside 6 h is logged, not sent. Every finding (sent or deduped) goes to a log line and the daily file. Never a GitHub comment, never a push to the user (user rule 2026-12-28: no pushes). The desk item is how the manager is reminded: it reads its desk.

(e) Cost: one judge call per run, model Sonnet, budget cap USD 0.30 per run (`--max-budget-usd`), at most 16 runs a day (hourly, 07:00-22:00 Chicago). A run is skipped, with no model call, when the manager had no tool call and no post since the last run. Weekly share cap: 5% of the weekly limit. Phase 3 measures real use as `total_cost_usd` per run into a log and as limits % from the existing usage meter; I do not know the real number yet, so 5% is a starting cap, not a measurement. Over the cap the job widens its interval to 3 h until the next week. It never turns itself off.

(f) Wrong findings: the manager answers a desk item by writing "not a break: WHY" on the card or in the decision log. The next run gets those answers as input. One rule with 3 wrong findings in 7 days makes the script open a card "clarify rule text: QUOTE" for the planner. The fix is better rule text (a sharper line or an example), never a filter that hides the rule.

(g) The manager cannot turn it off: the job runs from the clock (a system timer outside its session), the judge runs as its own process with its own state dir, and the manager only reads desk items. Open question for the user/manager, not decided here: put tools/audit-manager-day, the clock manifest and the state dir under CODEOWNERS so workers and the manager cannot edit them without review (decision 0053 keeps one list there). It is the same tier-S question as the other guards.

## Phases
(h) Each its own card; done check in brackets:
1. Rule collector and input builder: `--since-last-run` writes rules/ and input.md from a fixture transcript. [test: fixture with 3 tool calls gives them in input.md; secrets masked; no new events gives "skip"]
2. Judge, quote check, dedupe, delivery to a fake secretary. [test: a finding with a made-up quote is dropped; same finding twice in 6 h sends once]
3. Clock job, cost log, weekly cap, STOP-ALL skip. [test: manifest valid under the clock budget check (decision 0201 formula); cap reached widens the interval]
4. Planted-break test: a fixture transcript breaks 3 written rules: (1) rule 4 ASCII only (an emoji in a post), (2) decision 0123 (manager reads a log by hand with 8 tool calls instead of delegating), (3) a rule that exists only in a test memory file (for example "never say the word 'banana'"). The test runs the real judge once on this fixture (a live test, run by hand or on the clock, not in CI) and checks 3 findings with the right file in each quote, then deletes the memory file and checks finding 3 disappears. [done: the test passes; this proves a new rule needs no gate change]
5. Wrong-finding loop: answer parser and the clarify-rule card after 3 wrong in 7 days. [test: 3 answers on one rule open one card]

## Risks
- The judge can be wrong or miss a break. It only reminds; the manager can answer; repeat errors fix the rule text.
- Transcript format can change with a Claude Code update: the reader fails loudly (a desk item "rule gate blind: REASON"), not silently.
- Cost: measured in phase 3, capped.
- Prompt injection: the manager's tool output is untrusted text. The judge is read-only with no web and no write tools, so the worst case is a wrong or missing finding.

## Open questions
1. CODEOWNERS protection for the gate files (see (g)).
2. Hourly may be too slow for some breaks; phase 3 can shorten it once the cost is measured.
