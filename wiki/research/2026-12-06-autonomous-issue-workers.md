# How others run Claude Code from GitHub issues (2026-12-06)
<!-- Index: How others run Claude from GitHub issues -->

Goal: user files an issue from the phone; Claude works on the server alone; feedback and
blockers go back as issue comments; nothing hangs unnoticed. Sources read 2026-12-06.
Third-party projects below are NOT vetted (rule 6) -- ideas only.

## Official: Claude Code GitHub Action

https://code.claude.com/docs/en/github-actions, https://github.com/anthropics/claude-code-action
- Triggers: `@claude` in issue/PR comments, new issue body/title, issue assignment.
- Runs on GitHub-hosted runners (uses Actions minutes); auth by API key or subscription
  token (`claude setup-token` -> `CLAUDE_CODE_OAUTH_TOKEN`).
- Updates one progress comment as it works; can push branches and open PRs.
- Only users with write access trigger it. No default time limit ("Set workflow-level
  timeouts").
- **Not chosen (user, 2026-12-06):** it would not see global rules, memory, skills or the
  server, so it would not follow our methods.
- Actions billing: Free plan $12/month included (~2,000 Linux minutes at $0.006/min), Pro
  $18; public repos free. https://docs.github.com/en/billing/concepts/product-billing/github-actions

## Sortie (Serghei Iakovlev)

https://dev.to/serghei/from-github-issue-to-pull-request-running-claude-code-unattended-2d6o
- Polls every 30 s for label `agent-ready`; labels move `agent-ready -> in-progress ->
  review -> done`; removing the label stops re-dispatch.
- One clone per issue; `max_concurrent_agents: 1`; state in SQLite.
- **Stall timeout 5 min** (no output -> kill + requeue), turn timeout 30 min, retries with
  backoff. Budget cap `max_budget_usd: 5` per run.
- Pitfall the author admits: "run tests" was guidance, not an enforced gate; PR opened even
  when tests failed (`|| true`).

## cc-taskrunner (Stackbilt)

https://dev.to/stackbiltadmin/from-github-issue-to-merged-pr-building-an-autonomous-dev-pipeline-with-claude-code-8nl
- Hourly cron picks labeled issues into a queue.
- Risk tiers by rule, not by model: docs/tests/refactors run at once; bugfixes and
  features need approval.
- Hooks block interactive questions, force-push, deploys, secrets.
- Pitfall: agent often forgot its completion signal (11+ times a week); they check git
  commits as a second signal. Lesson: "Tight scope = high merge rate"; write issues like
  tickets for a junior engineer.

## claude-base (marenamat)

https://marenamat.github.io/claude-base/
- systemd timer every 4 min; a cheap pre-check decides whether to start Claude at all.
- File lock: one Claude at a time. Fresh Claude per tick; state in git files
  (`claude/context/`, `claude/questions.md`).
- Acts only on issues from one authorized user. Claude never pushes to GitHub; it prepares
  branches for human review.

## Reddit (community opinion, firsthand)

https://reddit.com/r/ClaudeCode/comments/1yefm7r/my_mac_mini_runs_my_claude_code_agents_24x7_while/
- 24x7 home server: tmux so sessions survive disconnects. A commenter has the same "it
  freezes while I'm away" problem; reply: smart plug power-cycle + auto restart.
- Searches for claude-code-action vs own-server experiences found nothing relevant.

## Ideas for us (small server, one Claude, phone user)

1. Cheap pre-check before starting Claude (claude-base): only start when there is work.
2. Labels as the control surface (Sortie): `agent-ready`, `in-progress`, `needs-input`,
   `review`.
3. Hard limits every run: stall timeout, run timeout, act only on the user's issues, never
   answer own comments (our 0011).
4. Enforce tests with code, not prompt text (both Sortie and cc-taskrunner learned this).
5. Don't trust the agent's own "done" signal alone; check real evidence (commits, tests).
6. Small, ticket-like issues.

Still open (decision 0001 build): fresh per issue vs continuing one conversation; user
prefers continuing (memory 2026-12-06).
