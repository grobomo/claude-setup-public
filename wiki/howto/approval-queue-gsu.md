# How the gsu approval queue works (#454, plan 450)

Cards waiting on a root step sit in "Pending approval". `tools/approval-queue` turns them into ONE gsu plan, so the user types gsu once.

## Put a card in the queue (manager, by PR)
1. Add `wiki/queue/N.steps` in a PR (protected path: the manager reviews it). Line 1 `# Title`, then one step per line: a path from `wiki/queue/allowlist.txt` and plain arguments.
   To install a fixed script first (#494), add a line `install NAME SHA256 REPO/PATH`. `/usr/local/sbin/NAME` must be on the allowlist and the file's sha256 on main must be SHA256. The plan then gets `$ gsu-file NAME SHA256 CLONE/REPO/PATH` (gsu checks the hash again at grant) and the fixed step `install -m 755 -o root -g root $GSU_FILES/NAME /usr/local/sbin/NAME`. Example: `wiki/queue/6.steps`. Editing the script means a new sha256 in the steps file; `tests/test_approval_queue.sh` test 28 fails until it matches.
2. Move the card to Pending approval. Card text, titles and comments are never read for steps: all of us post from one GitHub login, so text proves nothing.

## Run it
- `tools/approval-queue plan 10 11 > PLAN.md` (or pipe `board list "Pending approval"`). At most 5 cards, lowest number first.
- `approval-queue post PLAN.md ISSUE` posts the one ask (cards, plan hash prefix) on the "Approval queue" issue. `verify PLAN HASH` refuses a plan that changed after the ask.
- After the run: `audit PLAN RUN.LOG` lists ok / FAILED / unknown / not run per card. `after PLAN RUN.LOG` moves ok cards to Queued (board refuses Now, use tools/doing) and posts the failing output on failed ones.

## Why it is safe
- One gsu-check gate per card: a failing card does not stop the others (gsu counts a failed check as a result, not a failed run). Inside a card, `&&` stops at the first bad step.
- Only allowlisted root-owned scripts, plain arguments, never gsu-run-private.
- The plan is the file the user sees in gsu; the ask names its hash.

## Not done here (needs the manager)
- Secrets do not fit: a step whose output must stay off run.log (a new root secret, e.g. the #249 TOTP install, which uses gsu-run-private) cannot be a queue step. It needs its own gsu plan (#494).
- The plan adds root-owned files only through `install` lines. gsu itself does not print the plan hash yet; compare by reading the cards and steps.
- Deploy batch is card #453. The board column "Pending approval" and the count on the board facts line are phase 1.
- Pinning the ask is not possible through secretary; it is a normal ask.
