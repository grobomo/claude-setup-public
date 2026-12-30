# Approval queue: one yes for many cards (#459)
<!-- Index: Approval queue: one yes for many cards || (#459) -->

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
- Retire (#760): `after` also opens one PR that `git rm`s the `N.steps` of every card that passed. A failed or partial run keeps its file. Review and merge that PR; a card needing root again gets a new steps file. An open retire PR whose steps file changed on main after it was cut is stale: every queue-ask pass closes it, gsu card or not, and its other cards get a new PR in the same pass (#4076). A card is not retired while its steps start a detached job (`start-maintenance-detached.sh`) whose newest maintenance result does not name that job and end in a done line, or while a tracked file outside wiki/ names its `tests/test_queue_N_steps.sh` (it still runs that test); the log says why (#4145, RCA 0062).
- Tests and steps files (#2214): only `tests/test_queue_N_steps.sh` may read `wiki/queue/N.steps` (`tests/test_no_orphan_tests.sh` fails any other test that names one). The retire PR also `git rm`s that test and drops its `tools/local-tests.d` lines (a `.conf` left empty is removed) and its line in `tests/hermetic-header-allowlist.txt` (#4145), so the PR passes `run-local-tests`. Put new steps-file checks in that one test.

## Step kinds (wiki/queue/N.steps)
One step per line, plain words only. Two kinds:
- `PATH ARG...`: a fixed root script, PATH is a line of `wiki/queue/allowlist.txt` or of one `wiki/queue/allowlist.d/N.txt` (one file per card, #2172). New gsu PRs add their own allowlist.d file, not a line in allowlist.txt.
- `gsu-file SRC DEST SHA256` (#462): install a file as root. SRC is a path in the repo, read from origin/main only. SHA256 must equal the hash of that blob on origin/main. DEST must sit under a `file-prefix PREFIX MODE` line of the allowlist (in allowlist.txt or allowlist.d/*.txt; see those for today's list). No `..`. When DEST sits directly in a prefix folder, the gate uses `install -D`, so a new prefix folder is created on first use (#1052); deeper folders are never created.
- In the plan each file gets a pin line `$ gsu-file NAME SHA PATH` (gsu re-checks the hash at the grant, so a changed checkout is refused) and the card's gate runs `install -o root -g root -m MODE $GSU_FILES/NAME DEST`. Under /etc/sudoers.d/ it runs `visudo -cf` first.
- When main changes the file, the pinned hash is stale and the plan is refused: update the steps file in a new reviewed PR.
- A PR whose only merge conflicts are pin lines in `wiki/queue/*.steps`: `tools/repin-queue-steps BRANCH` merges main, keeps main's side, re-pins each `gsu-file` line to the merged tree and pushes only if the pin test and the mapped tests pass; any other case pushes nothing, exit 1 (#4108).
- Build the plan in the user's checkout (the pin line holds its path).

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
