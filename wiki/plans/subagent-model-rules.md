# Plan: subagent model rules per worker (#246)
<!-- Index: Subagent model rules (#246) || task-to-model table, daily check -->

Status: built (step 2 in #1090: `tools/sync-worker-rules` appends `modules/claude/subagent-models/worker-rules.md` to each worker CLAUDE.md; live homes get it on the next setup/deploy-main run). Steps 1, 3, 4 built (modules/claude/subagent-models, tools/report-subagent-models, #246). Audited 2026-12-16. Was: draft 2026-12-12. Split from #245. The user: each Claude worker should use Sonnet and Haiku subagents where they do the job well enough, to save tokens; needs a task-to-model list and a check that it is followed.

## What is true today (checked 2026-12-12)
- My `~/.claude/settings.json` sets `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` (#116, changelog row 2026-12-10). It was set by hand: no module deploys it, so claude2 (and later workers) do not get it.
- Last 2 days, from the `.meta.json` file Claude Code writes next to each subagent transcript (`~/.claude/projects/*/*/subagents/`): 14 general-purpose subagents ran on Sonnet, 18 web-fetch on Haiku, 0 on Opus. Routing works here.
- Docs (code.claude.com/docs/en/sub-agents, "Choose a model"): the order is per-call `model` parameter, then the agent file's `model:`, then `CLAUDE_CODE_SUBAGENT_MODEL`, then the main model. `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` makes the env var win over all. Built-ins: web-fetch and claude-code-guide are Haiku; Explore runs on Opus for subscription accounts; Plan follows the env var.
- Upstream: anthropics/claude-code#43869 (open) reports all routing falling back to the parent model. Not seen here, but it is why the check below reads the model that actually ran, not the one asked for.

## Rules (task -> model)
- Read or summarize a web page: Haiku (web-fetch).
- Reddit summary: Haiku (quarantined tool).
- Grep or read many files, logs: Haiku (`scan-files` agent, new).
- Multi-step research, code search: Sonnet (general-purpose).
- Mechanical judges (Stop hook): Haiku (`claude -p`).
- Write code, plans, decisions; security review; anything shipped: main model, no subagent.

Explore is not used: on this account it runs on Opus. The new `scan-files` agent (read-only tools: Read, Grep, Glob, Bash; `model: haiku`) takes its place.

## Steps
1. Module `modules/claude/subagent-models/`: the `scan-files` agent file, a settings snippet with the env var, and an install script for any worker account. Install for claude and claude2; changelog rows.
2. Rules text in the worker CLAUDE.md (the list above, short).
3. Check: `tools/report-subagent-models` tallies agent type x model from the `.meta.json` files for the last day, per worker. It flags any subagent on Opus and any agent type whose model is not the one in the list. It runs in the existing claude-usage-report timer (no new timer); flags go into the daily usage report.
4. Tests: fixtures with good and bad meta files; mutation check (drop the Opus flag -> a test fails). Unknown meta format -> loud error, not a silent zero.

## Phases (each one worker-ok card, in this order)

1. Module `modules/claude/subagent-models/`: `scan-files` agent, settings snippet, install script (built: #246).
2. Rules text in the worker CLAUDE.md template: the short task-to-model list from "Rules", placed where the worker account setup (`setup-worker-account`) installs it, plus a test that the installed file has the list. Today it is only in the module README.
3. Check `tools/report-subagent-models` and the daily usage report line (built: #246).
4. Tests with good and bad meta fixtures and the Opus-flag mutation (built: #246).

## Not chosen
- A PreToolUse hook that blocks Agent calls asking for Opus: it sees only the requested model, not the one that ran, and it adds a hook to every call. The report catches both cases, at no per-call cost.
- `_FORCE=1`: would also force Sonnet onto web-fetch (now Haiku) and block per-call Haiku.

## Research (rule 7)
- Reddit, community opinion, weak (search summaries only, no numbers): tiered routing is the common idea (lead plans, Sonnet reads, Haiku does chores); warnings that orchestrators drift off routing rules over time, which supports a check over trust.
- Web + github: anthropics/claude-code#43869 (routing bug, open); dev.to posts on Haiku subagents. No existing tool found that reports the model actually used per subagent; the meta files make it a short script.
