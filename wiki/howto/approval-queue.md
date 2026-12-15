# Approval queue: one yes for many cards (#459)

For the user and the manager. Plan: [450-pending-approval-queue.md](../plans/450-pending-approval-queue.md). Why: [decision 0063](../decisions/0063-pending-approval-status.md).

## The idea
A card that needs only a root step or a deploy approval does not wait alone. It moves to the board status **Pending approval** and names what it needs. You then approve once for the whole queue.

## Where to see it
The board has a column **Pending approval** (also in the comms app and the session facts count). `board move N "Pending approval"` puts a card there.

## Who does what
- Workers: write "needs gsu: why" or "needs deploy: why". They never write the steps.
- Manager: reviews the steps in a PR (`wiki/queue/N.steps`), moves the card to Pending approval, builds the plan.
- You: read the one ask, type gsu once (root steps) and tap approve once (deploys).

## Root steps (gsu)
Full steps: [approval-queue-gsu.md](approval-queue-gsu.md).
- Ask: one issue, "Approval queue". It lists the cards and a plan hash.
- You type gsu. It shows the same plan. Each card has its own gate, so one failure does not stop the rest.
- After: cards that passed go back to Queued. Failed ones get the output.

## Deploys
Full steps: [apply-pending-approvals.md](apply-pending-approvals.md).
- One workflow run of `apply-pending-approvals.yml` (Actions tab, Run workflow), one `fleet` approval in the run page. One tap covers the whole batch because it is ONE gated job that loops over the requests (spike 2: a job that starts after the tap asks again, so a job per request would cost a tap each; [decision 0066](../decisions/0066-one-gated-job-for-the-deploy-batch.md)).
- Dry run by default; apply needs an explicit input.

## Limits (on purpose)
- At most 5 cards per batch.
- Steps come only from reviewed files, never from card text.
- Anything not on the allowlist is refused.

## Check it works
- Queue is empty: no ask exists.
- Queue has cards: the board facts line shows the count and the ask lists the same cards.
- A plan changed after the ask: `approval-queue verify` refuses it.
