# How the gsu approval queue works (#454, plan 450)
<!-- Index: gsu approval queue: one plan for all cards || (#454) -->

Cards waiting on a root step sit in "Pending approval". `tools/approval-queue` turns them into ONE gsu plan, so the user types gsu once.

## Put a card in the queue (manager, by PR)
1. Add `wiki/queue/N.steps` in a PR (protected path: the manager reviews it). Line 1 `# Title`, then one step per line: a path from `wiki/queue/allowlist.txt` or `wiki/queue/allowlist.d/*.txt` and plain arguments. A card that needs a NEW allowed script adds `wiki/queue/allowlist.d/N.txt` (one path per line, same format; never append to allowlist.txt: two PRs then conflict, decision 0176). A symlink there is refused.
   To install a fixed script first, add a `gsu-file SRC DEST SHA256` line (#462, details in approval-queue.md). Example: `wiki/queue/6.steps` (#494). Editing the script means a new sha256 in the steps file; `tests/test_approval_queue.sh` test 30 fails until it matches.
2. Move the card to Pending approval. Card text, titles and comments are never read for steps: all of us post from one GitHub login, so text proves nothing.

## Run it
- `tools/approval-queue plan 10 11 > PLAN.md` refuses if a named card has no steps file.
- `board list "Pending approval" | tools/approval-queue plan > PLAN.md` plans only the cards it can run and prints one stderr line per other card ("#48 skipped: kind you"). At most 5 cards, lowest number first; skipped cards take no slot (#550).
- Each card has a kind (#550): `gsu` if `wiki/queue/N.steps` is on main; `deploy` if `wiki/queue/deploy-requests.json` on main has an entry with `"card": N`; else `you` (a phone step, an environment tap, a secret at a root terminal, a yes). `queue-ask` counts all three ("gsu: 3, deploy: 0, you: 4"), tags every card line with its kind and adds "- see #N" for each `you` card, outside the code block so GitHub links it.
- `approval-queue post PLAN.md ISSUE` posts the one ask (cards, plan hash prefix) on the "Approval queue" issue. `verify PLAN HASH` refuses a plan that changed after the ask.
- After the run: `audit PLAN RUN.LOG` lists ok / FAILED / unknown / not run per card. `after PLAN RUN.LOG` moves ok cards to Queued (board refuses Now, use tools/doing) and posts the failing output on failed ones.

## After the run is automatic (#645)
`watch-gsu-runs.py` (the gsu run watcher) calls `approval-queue after RUNID` once per run when the run's plan title starts with "Approval queue:" (ok or failed run alike; state file `gsu-after-seen` next to `gsu-watch-seen`, output in the watcher's log). Ok cards go to Queued by themselves; FAILED and stopped cards stay in Pending approval with a note.
- `secretary say` refuses even `--no-ask` while a card has an open ask marker (it would hide the buttons). `after` moves the card first and then tries the note; a refused note is one stderr line ("#N note not posted (open ask?)"), never a stop.
- `plan` skips a card whose same section (title, steps, pinned file hashes) already passed in an earlier run under `$SUDO_LOG_DIR` ("#N skipped: already passed in run ID"). Change the steps file to force a rerun. If every card passed, `plan` exits 1 ("no plan"). `plan` only prints; it moves nothing.
- `queue-ask` (#652) moves such a card to Queued itself, with the same note as `after` ("your steps passed"), and leaves it out of the ask. This covers an `after` that failed once (gh down) while the run was marked seen. If no card is left the ask is withdrawn: an ask never lists a card the staged plan does not hold. A failed move is one stderr line and is retried on the next run.
- The "your steps passed" note (from `after` or `queue-ask`) posts once per card and run (#4512, RCA [0117](../rca/0117-steps-note-repeats-hourly.md)): each posted pair is one "N RUNID" line in `STATE_DIR/approval-queue-noted`, so a repeated pass over the same run posts nothing. A refused note is not recorded and is retried next pass.
- Manual fallback: `tools/approval-queue after RUNID`.

## queue-ask stages the plan (#576)
`queue-ask` builds the plan itself (same code as `plan` on the board list: gsu cards only, max 5) and writes it to `~/.local/state/claude-setup/sudo-plans/450-approval-queue.md` (tmp + rename) before it posts. The ask carries "Plan sha256: HEAD16", the first 16 characters of that file's sha256 (`approval-queue hash FILE`). So gsu always finds the plan the ask names.
- Cards changed (or a steps file changed): the staged plan is replaced in the same step as the new ask. Nothing changed: no new ask, the file is left alone.
- Another plan in `sudo-plans/`, or a plan that cannot be built (bad step, no allowlist): nothing is posted, exit 1, one stderr line. Fix it, run again.
- Queue empty (ask withdrawn) or no gsu card in it: a stale staged plan is removed.

## queue-ask runs by itself (#683)
`queue-ask.timer` runs `modules/claude/continuous-work/run-queue-ask.sh` every 10 min (REPO from board.env): a card moved to Pending approval with `wiki/queue/N.steps` on main gets its plan staged and the ask posted within 10 minutes. No change -> no new comment. One log line per run (`~/.local/state/claude-setup/queue-ask.log`); a failure gets one secretary alert. `tools/board move N "Pending approval"` prints what will happen: "queue-ask will stage it" (steps on main), "not on origin/main yet: merge its PR" or "not a gsu card". Do not say "plan queued" before the timer posted the ask (#671).

## Why it is safe
- The gate is YOU reading the plan on the gsu screen. Root enforces none of the queue rules (audit G2, [review](../reviews/2026-12-15-gsu-batch-audit.md)): the tool runs as Claude's user, and so does everything it checks. Read every line before you type yes.
- What the tool does to make the plan trustworthy: steps only from `wiki/queue/N.steps` on origin/main, after `git fetch` and a check that origin/main equals `git ls-remote origin main`; `REF`/`REPO_DIR` from the environment are ignored (tests only); `plan` refuses while `sudo-plans/` holds other plans.
- One gsu-check gate per card (gsu-ask-check for a needs-input card, #3815): a failing card does not stop the others (gsu counts a failed check as a result, not a failed run). Inside a card, `&&` stops at the first bad step.
- Only allowlisted root-owned scripts, plain arguments, never gsu-run-private.
- A long step (a dnf update) can say `# limit N` (minutes, 1-120) on the line after the title in its steps file: the plan puts `$ gsu-limit N` right before that card's check, after its gsu-totp line if any: the window resets the limit after every step (#3935). Default is 10 minutes.
- A card that depends on another can say `# needs: N M` (card numbers; #2483). Its check runs only if each needed card passed earlier in the same run (or its steps file is already retired). Else the run prints `QUEUE-RESULT n SKIPPED (needs M)` and the card stays in Pending approval.
- A card whose run asks you for a link and a pasted code says `# needs-input: TEXT` (#3485): the plan puts it last, its gate is `$ gsu-ask-check` (reads the terminal, echo off, so the code is never shown or saved, #3815), and the queue ask quotes TEXT (#3770). While the installed window script lacks gsu-ask-check, the card is held ("Held: #N until gsu update").
- The ask names the plan hash; gsu does not show it yet.

## Not done here (needs the manager)
- Secrets do not fit: a step whose output must stay off run.log (a new root secret, e.g. the #249 TOTP install, which uses gsu-run-private) cannot be a queue step. It needs its own gsu plan (#494).
- The plan adds root-owned files only through `gsu-file` lines, and only under the allowlist's `file-prefix` folders. gsu itself does not print the plan hash yet; compare by reading the cards and steps.
- The deploy validator (`modules/vps-builder/validate-approval-requests.py`) refuses unknown keys, so a request cannot carry `"card": N` yet: until it accepts that key, no card shows as `deploy`.
- Deploy batch is card #453. The board column "Pending approval" and the count on the board facts line are phase 1.
- Pinning the ask is not possible through secretary; it is a normal ask.
