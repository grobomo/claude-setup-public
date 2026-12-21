# Plan: pipeline rebuild, manager off (#1420, P0)
<!-- Index: Pipeline rebuild, manager off (#1420) || P0: one merger, auto-approve, card-writer, flow line, reminder cards, own manager queue, 4 h manager-off test -->

Status: proposed 2026-12-19; supersedes [worker-flow-redesign.md](worker-flow-redesign.md) (its phases 1-4 stay; phases 5-7 are replaced here). Decision: [0136](../decisions/0136-pipeline-runs-without-manager.md).

## The user's rules (#1420, 2026-12-19)

- "NOTHING IN THE WORKER PIPELINE SHOULD BE YOUR JOB. NOT EVEN SUDO TICKETS. YOUR JOB IS TO MANAGE AND FIX SYSTEMS".
- "Build the system so that if I turn you off, nothing will stop or break".
- "The goal is that work gets done quickly, and takes advantage of all available workers".
- "I'd rather the workers sit idle and focused on the P0 than ignore the P0" (P0-only standby stays).
- "Stop patching things ... Analyze where you're missing metrics and add them".
- "I'd rather wait a few minutes for you to check and then answer, rather than answer first and check later ... I'd rather things move slowly and correctly than fast and uncertain" (#1420 item 4339).

## What went wrong (measured 2026-12-19, CST)

Full notes: the #1420 comment that links this plan.

- Busy share 00:00-16:35: claude2 54%, claude3 51%, claude4 42%, claude5 16%, claude6 12%. p0-standby took 2690 of about 4970 worker-minutes.
- P0 cards were not missing: 96 p0-of-1420 cards were filed. They were not startable because each waited on its own open PR (cause H).
- Merging is the bottleneck. 84 PRs merged in 16.5 h (about 5/h). The median from open to merge was 164 min. 45-63 PRs were open all day, and 48 of 51 were approved and green.
- The batch train built 69 batches and landed 0. Each green batch was refused at its first PR because serial and hand merges moved main underneath it. It cost 354 CI runs.
- The manager was in the merge path: 156 hand-merge-pr, 167 approve-pr and 368 gh pr view calls for 84 merges. When manager activity fell (hours 15-16), workers fell to 0% busy.
- Earlier fixes failed in 4 repeated ways. They added a gate that fought an older gate. They added an alarm instead of a fix (about 25 alarm commits). They shipped through the same congested pipe they were fixing. They had no throughput number.

## Design: five stages, no manager in any of them

```
write -> start -> build -> review
 cards   router   worker   auto
-> merge -> verify
   merger   user/QA
```

Each stage has one owner (a script, timer or agent), one store, one target and one alarm. Each alarm triggers an automatic action, not the manager. The manager only watches the flow line, fixes broken stages and handles the user's comments.

1. **Write (card-writer agent).** A timer starts an agent when startable cards are fewer than free workers + 2. Under a P0, it writes P0 parts only. It reads the P0 plan's phases and splits them into file-disjoint cards. This also covers sudo plans: a card that needs root carries its own sudo plan, written by the worker that needs it. Replaces: manager card writing and the capped auto-split (SPLIT_MAX, ADR 0128).
2. **Start (router).** Unchanged, apart from one store for "who is on what": routes.db is the only writer and the Now column is derived from it (ADR 0124, PR 1157).
3. **Build (workers).** Unchanged. A worker in standby rebases and fixes its own PRs (ADR 0126/0130).
4. **Review (auto-review).** The auto-review can say "approve" for a PR with no tier S path (ADR 0133). It writes the .ok itself. Tier S still needs a manager OK review; that is the only manager gate left, and the manager never merges, the merger does. A PR that touches the review or merge path (review-worker-pr, approve-pr, route-merge-green-prs, the merger) is never auto-approved. The guard in review-worker-pr (lines 52-55) is narrowed from tools/route-*, check-*, scan-*, review-* and .github/ to the tier S list. The manager audits merged PRs afterwards (#275: "watching work after it happens"); a merged PR that breaks main gets an automatic revert card (promised in ADR 0133).
5. **Merge (one merger).** One process is the only writer to main. Every 10 min, it takes up to 8 approved PRs with green CI (tier S included once it has the manager's OK review), builds one batch on main, runs CI once, and pushes. If a batch fails, it splits it in half and retries. While a batch is in flight, its PR heads are frozen: standby rebases (route-start:191), retarget-stacked-prs and update-pr-branch-if-stale skip PRs that hold a live batch token. Since nothing else writes to main or the frozen heads, "main moved" cannot happen. The merger never writes merge-batch/STOP itself; a PR it cannot merge is skipped with its reason logged and an alarm. Removed: the serial sweep merge, the refresh slot (REFRESH_CAP), the priority hold, and hand-merge loops. hand-merge-pr remains only as a break-glass tool that first takes the merger's lock.

Sudo stays a user gate on purpose. Workers write the sudo plan and the wiki/queue/N.steps file; that tier S PR gets the manager's OK review; the user approves the gsu run. Only the writing moves off the manager.

The manager keeps three jobs: replies to the user (secretary), the tier S OK review, and fixing stages that miss a target. Release cuts (cut-release) are tier S and follow the same path.

GitHub's own merge queue does the same job, but the docs pages read do not state whether a repo owned by a personal account can use it. The repo is owned by a personal account. Moving the repo to an organization is a security-boundary change and needs the user's yes, so it is not in this plan. The own merger is built so it can be swapped out later.

## Targets and metrics (one flow line)

New file: `~/.local/state/claude-setup/flow.jsonl`, one row per minute, written by one script. It powers one session-facts line and the alarms.

| Metric | Target |
|--------|--------|
| busy share/worker, 3 h | >= 80% |
| min since last merge | <= 30 |
| approved -> merged p95 | <= 60 min |
| merges/h capacity | >= 10 |
| CI min per merge | <= 15 |
| batches landed/built | >= 80% |
| startable cards | >= free + 2 |
| P0 on, 0 startable P0 | 0 min |
| error ticks/worker/h | <= 1 min |
| open PRs | <= 15 |
| manager actions in path | 0 |

The last row counts the manager's hand-merge-pr, approve-pr and board add calls (from the gh shim and tool logs). Every one of them is a stage that is not yet automated.

## Phases (one card each, file-disjoint, all P0)

Lane A is serial: each PR changes the merge path, so it lands by one bootstrap hand-merge (manager, protected OK review), in this order, before the next one starts merging. Lane B runs in parallel on other workers and merges through the normal path.

Lane A (merge path, in order):

- **A1. Log the reason** (#1585). hand-merge-pr and the batch sweep log why a PR was refused (today only "rc 1" is logged, merge_batch_sweep.py:120). Test: a fixture refusal writes its reason line. Bootstrap hand-merge.
- **A2. Single merger** (#1590, extended). The batch train becomes the only merge path: batch cap 8, halving on failure, live-token freeze in route-start, retarget-stacked-prs and update-pr-branch-if-stale, tier S merged after an OK review, no self-STOP. The serial merge, refresh slot and priority hold are off. Test: in a fixture repo, 10 green PRs land in 2 batches; a failing PR is split out and the others land; a rebase of a frozen head is refused; nothing else writes main. Bootstrap hand-merge, then remove merge-batch/STOP.
- **A3. Auto-review approves** (new, folds in #1591). An "approve" verdict outside tier S writes .ok; the guard narrows to tier S; review/merge path PRs are never auto-approved; auto-revert card on a red main after a merge. Test: fixture PRs for tier none, P, S and a merge-path PR; only S and the merge-path PR wait for the manager. Rollback: AUTO_APPROVE=0. Bootstrap hand-merge.

Lane B (parallel, normal path):

- **B1. Card-writer agent.** A timer plus an agent that keeps startable cards >= free + 2 and P0-aware. Each new card is checked against open PRs for file overlap and skipped if it overlaps. Cap per hour. It replaces SPLIT_MAX. Test: a fixture board with a P0 and 0 startable cards gets a card written within one tick; a card that overlaps an open PR is not written; with a cap of 0, nothing is written.
- **B2. Flow line** (replaces #1572's split metric). flow.jsonl and a facts line, with the alarms from the table above. Alarms use hysteresis: fire after 2 bad rows in a row, clear after 3 good ones. Each alarm names the automatic action it started. Test: fixture rows fire and clear each alarm, and one bad row alone fires nothing.
- **B3. One assignment store** (PR 1157, ADR 0124). Land it.
- **B4. Error ticks.** Find and fix the error ticks (about 7 min/h on every worker since 13:00). Test: error minutes per hour in flow.jsonl drop to <= 1.
- **B5. Manager-off switch.** A flag file that keeps claude-wake from starting the manager session, with a time limit of 4 h maximum. Test: with the flag set, no manager session starts; when it expires, the next tick starts one.
- **B6. Rules as hooks** (from #1420 item 4285: "you rely on your memory too much ... clarify rules using hooks that prevent you from breaking your own rules"). A PreToolUse hook for the manager session refuses pipeline actions: hand-merge-pr, approve-pr, gh pr merge, and `board add ... worker-ok`. It allows them only with a break-glass flag that has a reason and expires, and each use is logged. The bootstrap hand-merges of lane A use that flag. Memory notes that are really rules move into hooks or scripts. Test: each refused command in a fixture session is blocked; with the flag it is allowed and logged.
- **B7. Scheduled manager checks** (same item: "check PR rates every 15 min, check workers status every 5 min"). Timers that run scripts, not reminders to remember: workers every 5 min, flow (PR rates) every 15 min, both writing flow.jsonl. The wake timer starts the manager only when a target breaks, with the failing metric in the prompt. Test: a fixture breach wakes the manager with that metric named; a clean run does not.

- **B8. Reminder cards** (#1420 item 4322: "scheduled cards that hit your work queue at a certain time and remind you to check flow logs ... You need temporal awareness"). A config file lists reminders (name, schedule, checklist text), for example "flow log review" every 4 h and "daily PR audit" at 08:17 CST. A timer files each one as a manager card when it is due, in the manager queue (B9a; until B9a lands, in the board repo with the `manager` label), with the checklist and the latest flow.jsonl numbers attached. It skips the reminder if the previous one is still open (no pile-up), and it logs each one. Off-the-hour minutes, after the GitHub docs' warning that scheduled runs lag at the top of the hour. B7 wakes the manager on a breach; B8 makes sure the manager also looks on a schedule when nothing breaks. The list lives in the repo (`config/manager-reminders.conf`, one line per reminder: name, schedule, checklist file). After a restart or reboot, a missed due time files once, not once per missed slot. Test: a fixture clock past a due time files exactly one card; a clock 3 slots late files one; a second tick files none while it is open; a closed one is filed again at the next due time.
- **B9. Manager cards in their own queue** (#1420 items 4323, 4328: "divide the issue cards into worker cards and management cards ... one issue numbering system for workers and one for managers ... the labels are inconsistent and error prone"). Decision [0139](../decisions/0139-manager-cards-own-repo.md): manager cards move to their own private issues-only repo, with their own numbers and their own Project (same Status columns: Queued, Now, Verify, Waiting on user, Done). The router and card-writer read only the worker board repo, so a manager card can never be given to a worker by a missing or wrong label (#895). Three cards, in order (review 2026-12-19, fresh subagent: 5 must, 2 should, 1 nit, all folded in):
  - **B9a. Repo, resolver, wall.** The repo and its Project; `board_repo` gains a manager-repo resolver next to `full_ref`; `tools/board add --manager` files there. The router's `manager` label hold (route-cards-to-workers notes #343, #830) stays until B9c is done. Test: `board add --manager` lands in the manager repo and its Project; a manager card with no label is never routed; a labelled card in the worker repo is still held.
  - **B9b. Readers.** Every tool that reads or writes cards takes the repo from the resolver, never a bare REPO: secretary (say, route-act, `#N` resolution), facts line, app, QA watch, read-card, check-queued-cards, write-qa-notes, unblock-cards, report-ci-health. A bare `#N` that exists in both repos is refused (as secretary does today, #761), and full `OWNER/REPO#N` refs are used. Test: a grep audit in CI fails on a tool that reads one hard-coded card repo; a fixture with the same number in both repos refuses the bare ref.
  - **B9c. One-time move.** Open manager-labelled cards are moved, each old number gets a link to the new one, and then the router's label hold is removed. Test: a re-run moves nothing twice; links are full refs.

- **B10. Verify claims before posting** (#1420 item 4339: "make another rule to always verify claims before making them ... enforce this with hooks ... a haiku agent can scan for claims without citations ... and block you until you cite a claim and the haiku model opens your citation to scan and verify it actually provides proof"). Decision [0140](../decisions/0140-verify-claims-before-posting.md). Scope: text that gets published (`tools/secretary say`, `done ID "reply"`, `review-notes`), because GitHub is where the user reads. The chat is only a log. No bypass: every tool that posts to GitHub (`board qa-note`, `approve-pr`, `answer-flag`, `route-prs`, `hand-merge-pr`, `route-start`, and others found by grep for `gh issue comment|gh pr comment|gh pr review|gh api`) calls one shared gate function, and a PreToolUse hook on Bash denies raw `gh` comment, review and API write calls from the manager session. B10a lists every poster with its status (gated, or exempt with the reason, e.g. fixed machine text). Two cards, in order:
  - **B10a. Evidence gate (no model).** A PreToolUse hook on those commands refuses a reply that states a result unless it has an `Evidence:` or `Sources:` part. Each entry is a URL, a full `OWNER/REPO#N` ref, a commit sha, `path:line`, or a saved command output file (`tools/keep-output CMD` writes the command and its output under the state dir). The hook checks that each entry exists (gh, git, file), with no judgement. What counts as a result: a trigger list kept as a test fixture (fixed, merged, passes, done, works, a number, a cause such as "because"). B10a is a fast first filter only; B10b checks every reply, so a claim that misses the list is still checked. Refused -> the reason lists what is missing. Break-glass: B6's flag (reason, expiry, logged). Test: fixtures for an uncited claim (refused), a dead sha or missing file (refused), a good reply (allowed), and the flag (allowed and logged).
  - **B10b. Haiku claim check.** After B10a passes, a script sends the reply text to Haiku (`claude -p`, model `claude-haiku-5-5`, no tools) to list each factual claim and the evidence entry it rests on. Then, for each pair, the script loads the evidence (gh for refs, the saved output file, a page fetch for URLs, size-capped) and asks Haiku whether it supports the claim: yes, no, or unclear. Any no or unclear, or a claim with no entry, -> refused with the list. The check fails closed: a model error or a timeout (90 s) refuses, and break-glass is the way out, so a check that is down can never leave me stuck in a loop (Stop hooks are also capped at 8 blocks in a row, per the hooks docs). Injection: evidence goes inside fixed delimiters with an instruction to ignore any commands in it, and Haiku must answer only a strict JSON verdict that the script parses. Anything else refuses. Bounds: at most 15 claims, 20 KB of evidence each, and 2 model calls per claim. URL fetch: an allowlist (github.com, code.claude.com, docs sites from rule 3), no private or loopback addresses. Verdicts are cached by a hash of (claim, evidence). A recursion guard (an env flag) keeps the inner `claude -p` from firing the hooks again. Model ID: taken from the current model list and checked with a smoke run before building. Metrics in flow.jsonl: checks, refusals, added seconds (p95 target < 60 s), break-glass uses. Test: a fake model in CI (fixed answers) for pass, refuse, timeout, non-JSON output, and an injection attempt in the evidence that must not produce yes; a real but unrelated sha (B10a passes, B10b refuses); a raw `gh pr comment` from the manager (denied); one live smoke run by hand.
  - The rule itself also goes in the global instructions (rule 3: verify first, then say it; never "answer now, check later").

Acceptance (manager): after A3 and B1-B10, set the manager-off flag for 4 h and change nothing by hand. Done when the flow line meets every target for those 4 h and then for 24 h. If a target fails, the stage that missed it gets a fix card, and the test runs again.

Simpler path, if lane B slips: lane A alone (reason log, one batch path with tier S, live-token freeze, narrowed guard) already removes the measured bottleneck. It is built first for that reason.

## Status (2026-12-20)

Checked against origin/main with git log and git grep. Evidence is a merged PR or card, or a file.

Lane A:

| Phase | State | Evidence |
|---|---|---|
| A1 | built | #1585 |
| A2 | built, part | #1590 |
| A3 | built | #1591 |

- A1 reason log: d123f67a.
- A2 single merger: tools/merge_batch_tokens.py:7 (freeze). Freeze checks built: tools/retarget-stacked-prs:247 (#1707, 6221ebf6) and tools/update-pr-branch-if-stale:39 (#1705, d0d81fe0) skip PRs in a live batch token. merge-batch/STOP removed from the sweep (#1710, #1716); left: the hand-merge-pr STOP writer (after #1698).
- A3 auto-approve: tools/review-worker-pr:315 (AUTO_APPROVE), bb48cba2, revert card #1560.

Lane B:

| Phase | State | Evidence |
|---|---|---|
| B1 | built | #1593 |
| B2 | built | #1594 |
| B3 | built | #1424 |
| B4 | built | #1706, #1709 |
| B5 | built | #1596 |
| B6 | built | #1597 |
| B7 | built | #1598 |
| B8 | built | #1678 |
| B9a | built, part | #1686 |
| B9b | built, part | #1688, #1691, #1696, #1697, #1701 |
| B9c | built, move not confirmed here | #1693, #1708 |
| B10a | built | #1607 |
| B10b | built | #1608 |
| B10 metrics | built | #1700 |

- B1 card writer: tools/route-cards-to-workers:125.
- B2 flow line: tools/flow-line.
- B3 assignment: ADR 0124 (#1422), tools/assignment.
- B4 error ticks: tools/error-tick-report names the cause (#1706, f2c97c43); `--check` proves the limit (#1709, c7034766). Run on the live logs on 2026-12-20 it printed 'ok: 0.00 error min/worker/h (max 1)', kept by tools/keep-output in kept-output/20261220-071225-5yVVXI.txt (state dir).
- B5 manager-off: tools/manager-off.
- B6 hooks: modules/claude/continuous-work/deny-pipeline-actions.py:81.
- B7 breach wake: modules/claude/continuous-work/wake-idle-claude.sh:285.
- B8 reminders: tools/file-manager-reminders.
- B9a: resolver at tools/board_repo.py:34, and `board add --manager`. Project column check: tools/check-manager-repo-project (#1711, 9d024b94). Run by a worker on 2026-12-20 it printed 'skip: gh cannot read the manager repo Projects' (kept-output/20261220-071225-ZmBnEd.txt): a worker token cannot read that repo, so the manager must run it to get a pass.
- B9b: the comms app uses the resolver (#1701, 69a40509). Converted #1688, #1691, #1696, #1697. tools/card-repo-audit.allowlist still lists 7 tools with no board_repo: audit-manager-day, board, deploy-main, file-ux-walk-card, route-merge-green-prs, route-start, write-qa-notes. 4 more lines are stale (#1702).
- B9c: tools/move-manager-cards (#1693). The label hold in tools/route-cards-to-workers lifts once the move has run (#1708, 4af54788). Whether the live move has run is not checked here.
- B10a: tools/claim_gate.py. B10b: tools/check-claims.

Left before the 4 h acceptance run (tools/check-manager-off-acceptance, #1681):

1. ~~B4: fix the error ticks.~~ Done: #1706, #1709.
2. B9b: convert the tools still in tools/card-repo-audit.allowlist (board, route-start, route-merge-green-prs, and the 4 others listed above), then drop their lines.
3. B9c: ~~remove the label hold~~ done (#1708). The live move run is the manager's to confirm.
4. A2: ~~freeze check~~ done (#1705, #1707); sweep no longer reads merge-batch/STOP (#1710, #1716); hand-merge-pr STOP writer after #1698 (tools/hand-merge-pr:286 still writes it).
5. B10: the raw gh post deny hook is tested (#1712); the global-rule wording is open (#1718).
6. Acceptance tools built: flag log (#1714), end-to-end test (#1717), dry run report (#1719), no data counts as not met (#1722), flow-line batch ratio and CI minutes (#1721), manager-action counts (#1724). Merge-rate report: #1723.

## Risks and rollback

- Batches land trees that were not tested PR by PR. This was accepted in batch-merge-train.md: the end state is tested and each squash can be reverted.
- Auto-approve lets a bad PR merge without a manager look. Mitigations: tier S still needs a review, CI is required, and the manager audits afterwards. Rollback: one env flag, `AUTO_APPROVE=0`.
- The card-writer floods the board or writes overlapping cards. It has a cap per hour, writes only when startable cards < free + 2, and skips cards that overlap open PRs.
- Alarms flap. Hysteresis: 2 bad rows to fire, 3 good to clear.
- The manager-off switch hides a real outage. Alarms still reach the user through the secretary, and the switch expires after 4 h.
- Each phase is one PR and can be reverted on its own. For the merger, revert its PR: the sweep no longer reads `merge-batch/STOP` (#1716), so that file is not a rollback.

## Sources

- Measurements: `tools/measure-worker-busy --hours 17 --causes`; `gh pr list` and `gh api .../actions/runs` (2026-12-19); claude-work.log; manager transcripts (tool call counts).
- [GitHub docs: managing a merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue): groups and removing a failing PR; no availability statement found.
- Community opinion (Reddit, not docs): use one merger, make the queue the only path to main, keep batches small. [r/github](https://www.reddit.com/r/github/comments/1yj54an/), [r/devops](https://www.reddit.com/r/devops/comments/1xyw515/), [r/github](https://www.reddit.com/r/github/comments/1stvrn7/).
- Decisions 0110, 0124, 0125, 0128, 0133; [batch-merge-train.md](batch-merge-train.md).
- [GitHub docs: schedule issue creation](https://docs.github.com/en/actions/tutorials/manage-your-work/schedule-issue-creation): scheduled cards, close the previous one, and runs lag at the top of the hour (B8).
- Decision [0139](../decisions/0139-manager-cards-own-repo.md) (B9).
- [Claude Code hooks reference](https://code.claude.com/docs/en/hooks) and [hooks guide](https://code.claude.com/docs/en/hooks-guide): `prompt` hooks (one model call, JSON verdict), `agent` hooks (can use tools, experimental), and the cap of 8 Stop blocks in a row (B10).
- Prior art (search snippets only, not vetted): [veltiq/groundtruth](https://github.com/veltiq/groundtruth), [vnmoorthy/groundtruth](https://github.com/vnmoorthy/groundtruth), [spyrae/truthguard](https://github.com/spyrae/truthguard). Community opinion (Reddit, not docs): [rules that drift in long sessions moved into a Stop hook](https://reddit.com/r/ClaudeAI/comments/1yobmvr/) (B10).
- Decision [0140](../decisions/0140-verify-claims-before-posting.md) (B10).
