# Plan: manager decides "needs you" cards; one approval queue (#450)
<!-- Index: Pending approval queue: manager decides, one gsu or deploy for all || accepted, #450 -->

Status: done 2026-12-15 (accepted 2026-12-14, user vision #450; board status, approval-queue gsu batch, apply-pending-approvals workflow, howto, decision 0063).

## Ask (user, #450)
"I'd like manager to start deciding the cards that are asking me to make a decision in the 'needs you' status. If gsu or deploy approval is needed, put them in a new status group called 'pending approval' and make a single gsu run or deployment take care of all issues in the pending approval group, like an approval queue."

## Rules this changes
- "Waiting on user" is now only for things no tool can batch (for example a step on the user's phone). Decisions: the manager makes them, records the why on the card, and moves on. This includes choices that were asked as a/b questions.
- A card that needs only a sudo step or an environment approval moves to a new board status, **Pending approval**. It names exactly what it needs: `Needs: gsu` with its sudo steps, or `Needs: deploy` with its workflow and inputs.
- The security boundary does not move: the user still types gsu and still taps approve. The batch only makes it one gsu and one tap for the whole queue. Every step stays visible before the yes.

## Phases
1. **Board status** (manager, now): add the "Pending approval" option to the project's Status field (gh api). `tools/board` and the comms app learn it: a column in the app, counted in the session facts, and `board move N "Pending approval"`. Test: board move round-trip on a test card; the app shows the column.
2. **Decide the current cards** (manager, now): go through "Waiting on user" and decide, move to Pending approval, or keep (with a reason). Each move gets a short note on the card.
3. **gsu batch** (worker): `tools/approval-queue gsu` builds one sudo plan from every Pending-approval card marked `Needs: gsu`. Steps are grouped under a header per card (`## #249 TOTP install`) and the order is fixed. It uses the existing gsu v6 plan format, so gates, cancel and the time limit still apply. One card failing does not stop the others (each card's block runs under a gate). The audit names a result per card. After the run, cards whose steps passed go back to Now for their owner, and failed cards get the failing output.
   Tests: plan built from 2 fake cards; a card without steps is refused; one failing card leaves the others ok; the audit lists both.
4. **Deploy batch** (worker): one workflow, `apply-pending-approvals.yml`. Its jobs each use the `fleet` environment, one job per queued deploy request (matrix from a JSON file the manager commits or passes as input). GitHub asks for approval once per run and environment, so one tap approves every job. The existing deploy workflows become reusable (`workflow_call`) so there is no copy of their logic.
   Check first (docs): that one approval covers all jobs in a run that use the same environment.
   Tests: dry-run with 2 requests, shown as 2 jobs; a malformed request fails validation before any approval is asked.
5. **One ask** (worker): when the queue is non-empty, the secretary keeps one pinned ask on a single "Approval queue" issue. It lists the cards, says "gsu: N cards, deploy: M cards", and gives the run link. No per-card asks. The board facts line shows the count.
6. **Docs + lesson**: howto `wiki/howto/approval-queue.md`; a decision record for the new status; a ux-principles entry ("one approval for many").

## Review findings folded in (fresh subagent, 2026-12-14)
- **Steps never come from card text.** Manager and workers post from one GitHub account, and the `[claude]` prefix is only text. The steps for card N live in `wiki/queue/N.steps`, on main, put there only by a manager-reviewed PR. Workers may only write "needs gsu: why". The batcher reads only those files and refuses any step that is not on the allowlist of fixed root-owned scripts. Test: a forged `Needs: gsu` comment is ignored.
- **The user sees what they approve.** The ask shows a plan hash, and gsu shows the same hash. A plan that changed after the ask is refused. The batch size is capped (5 cards). gsu shows a one-line summary per card, then the full steps. `gsu-run-private` is never allowed in a batch. Tests: a stale plan is rejected; a card added after the ask is not run.
- **One gate per card**: v6 has a single gsu-check gate. Phase 3 must first confirm (with a test) that several sequential gates work, or extend v6 to allow them.
- **Deploy spike first**: GitHub docs do not say one tap covers all jobs (docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments). Build a 2-job throwaway workflow and count the taps. Fallback: one job that loops over the requests. Keep `workflow_dispatch` beside `workflow_call`, use `secrets: inherit`, pin ref to main, validate the request JSON (sign-log-cert's `csr_b64` is user data).
- **Phase 2 window**: until phases 3-4 ship, cards in Pending approval keep their existing single ask (today's gsu or run link), so nothing is stranded.
- More tests: a cancel mid-batch marks the remaining cards "not run"; with gsu and deploy on one card, a gsu failure skips its deploy; an empty queue gives no ask.
- Phase 5 (one ask) is built together with phase 3.

## Open points (manager decides; record in the decision record)
- A card that needs both gsu and deploy: it is listed in both batches; gsu runs first.
- Ordering inside the gsu batch: card priority, then card number.
