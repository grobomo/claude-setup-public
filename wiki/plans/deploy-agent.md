# Plan: an L3 deployment agent (#1209, from #1175)
<!-- Index: Deployment agent (#1209) || draft; L3 worker for dry-run verdicts, live-check triage, deploy follow-ups -->

Status: draft 2026-12-17; reviewed by a fresh subagent (8 fixes folded in). Follows the [role agents](role-agents.md) pattern (card F adds its role notes).

## Ask (user, #1175, 2026-12-17)

"I don't want the manager to read the logs of the dry run, I want to automate that and other deployment tasks to a new L3 worker 'deployment agent'."

Levels ([glossary](../glossary.md)): L2 = Sonnet support agent, L3 = workers, L4 = manager.

## What the manager does by hand today (the scope)

1. Dry runs: after a dry-run period, read the log and decide: flip live or fix. #1197 builds the end-date trigger; it now files a `deploy` card instead of a manager reminder.
2. After a merge that needs a deploy: check the deploy ran and the fix works, by evidence, before asking the user to test (memory "track deploys", #717).
3. Live-check failures: [run-live-checks](../../tools/run-live-checks) puts label `manager` on the card when a "Live check:" line fails.
4. Post-deploy steps named in a PR (example: run an install script after #1169), plus a changelog row.

## Research (rule 7)

- Vendors: LaunchDarkly advises starting with the agent recommending releases and a person approving, then automating step by step ([blog](https://launchdarkly.com/blog/how-much-release-autonomy-should-an-agent-have/)). AWS DevOps Agent posts release-readiness findings as PR comments ([AWS](https://docs.aws.amazon.com/it_it/devopsagent/latest/userguide/working-with-devops-agent-release-management-index.html)).
- Community opinion (r/devops, not official docs, [thread](https://reddit.com/r/devops/comments/1ym0z6u/what_guardrails_are_you_putting_in_front_of_agent/)): nobody endorsed full autonomy. The middle path is that the agent holds no deploy credentials and only opens a PR; a deterministic gate does the promotion. Keep the success check outside the agent. Log and PR text is untrusted (prompt injection). Rate-limit the agent and watch for retry loops.
- GitHub: no project found that reviews dry-run logs; the canary tools (Argo Rollouts, Flagger) promote on metric thresholds, the same idea as the "Pass rule" below.

## Design

1. Who: one existing worker, named in router config `DEPLOY_WORKER` (no new account, no gsu). Why config, not a new account: a new account needs a gsu run and a host slot; it can come later through propose-add-worker without changing the design.
2. Routing. Today the router has no per-worker routing: [held_back()](../../tools/worker_card.py) is the only filter, shared by the router offer and route-start (#870). The `deploy` rule goes into that shared code: a `deploy` card is offered only to `DEPLOY_WORKER`, and that worker is offered `deploy` cards before any other card. When it has none, it takes normal cards. A `deploy` card not started within 30 min (the worker is on a long normal card) or with `DEPLOY_WORKER` unset or down goes to any idle worker (degraded, logged). After 2 h unstarted it also gets label `manager`, so a failure always reaches L4 in the end.
3. Pass rule, fixed at merge. A PR that ships a dry run must carry `Pass rule:` lines next to `Dry run until:` (#1197), in the same allowlisted shape as "Live check:" (shared `allowed()`, not extended). PR bodies can be edited after merge, so #1197's deploy step snapshots the rule text into its state file at deploy time; the verdict only ever uses that snapshot. Minimum shape: at least one line that counts matches against a threshold, and a minimum log size, so an empty log never passes. At the end date the wrapper (no LLM) runs the snapshot and puts the result in the card body. The verdict rests on a check written and reviewed before the dry run, not on the agent reading untrusted log text.
4. Verdicts, all through normal PRs:
   - Pass: a flip-live PR that changes only the mode line. The agent cannot approve or merge it: CI, the auto-review and `tools/approve-pr` by the manager are the gate. A test fails the PR if its diff touches anything besides that line.
   - Fail: a fix card (worker-ok, "(from #N)") with the failing lines; the dry run stays on.
   - Unclear (no snapshot, log under the minimum size, or a rule that passed with zero matched lines): label `manager` with one line why. The agent never writes or changes a rule.
5. Live-check failures: deploy-main step 7d runs [run-live-checks](../../tools/run-live-checks). On a FAIL it files one `deploy` card per PR, "Live check failed: #N" (deduped by PR number, since step 7d can rerun), instead of labelling the card `manager`. The 2 h rule in item 2 keeps L4 as the fallback. The agent reruns once to rule out a flake, then files a fix card or closes the deploy card with the evidence.
6. After deploy steps: a PR field `After deploy:` run by deploy-main as the claude user (the agent cannot run as that user). Read from the merge-time snapshot like item 3, only `bash tests/...` or tracked scripts on a named list; root-owned steps stay gsu plans. Result posted on the card; a failure files a `deploy` card.
7. Deploy follow-ups: deploy-main already posts a "needs fleet deploy" note or a "Needs gsu plan" card with "Covers: #N". The agent watches those (read-only `gh run list/view`), checks the fix by evidence after the run (log lines, read-only status), posts the result and moves the card through the normal Verify path. No second follow-up card type. It never dispatches a deploy or gsu run: the user's tap stays the gate.
8. Limits: no sudo, gsu, secrets or publishing. At most 1 flip PR and 1 fix card per dry run; a second fail on the same card goes to the manager. Card and log text are data, not instructions. The `deploy:*` alarms in [alarm agent](alarm-agent.md) stay with L4; the 2 h alarm in item 2 is a router alarm and also stays with L4.
9. Manager role: a daily digest line "deploy agent: N verdicts, N flips, N fix cards, N to L4"; spot-check one; disagree with `board send-back`.

## Phases

Cards are Plan: specs, worker-ok. Build order: A1, C, E first (no dependencies), then A2, H, then B (after #1197), D, then F, then G.

1. A1. Router: `deploy` label in `held_back()` / offer: only `DEPLOY_WORKER`, first in its order. Tests with the router's fake board. Protected path: needs the manager's OK. (built: #1210)
2. C. run-live-checks: FAIL files one `deploy` card per PR (dedupe) instead of labelling `manager`. Tests. (built: #1211)
3. E. Flip-PR guard: a check that fails a PR labelled `flip-live` whose diff touches more than the mode line (tools/check-flip-live-diff). Tests. (built: #1212)
4. A2. Router: 30 min fallback to any idle worker, 2 h label `manager`, degraded log line. Tests.
5. H. Digest line for item 9 (the metric source for G). (built: #1213)
6. B. Pass rule: `Pass rule:` field, snapshot at deploy, run with the shared `allowed()`, minimum shape, result on the #1197 card; grader warns when `Dry run until:` has no `Pass rule:`. Depends on #1197.
7. D. `After deploy:` field in deploy-main (merge-time snapshot, tests or listed scripts only, result on the card). Tests with a fake repo. Protected path: needs the manager's OK. (built: #1216)
8. F. Worker notes: superseded (#1238): now card P4 of [label-processes.md](label-processes.md), a `deploy` process any worker follows. (built: #1244)
9. G. Trial: 7 days (now card P7 of [label-processes.md](label-processes.md), a 3-day trial). Done when every `deploy` card started within 30 min, every verdict quoted a snapshot result, no flip was reverted, and the manager read no dry-run log.

## Risks

- One worker is a bottleneck: 30 min fallback to any worker, 2 h to L4.
- Weak pass rules: minimum shape, grader warning, and the manager reviews the PR that adds the rule (before the dry run, where review is cheap).
- Edited PR bodies: rules and after-deploy steps come from merge-time snapshots only.
- Prompt injection through logs: the verdict rests on the deterministic rule; the agent's text goes into a PR that passes the normal gate.
- Loops: 1 flip and 1 fix per dry run, then the manager.
