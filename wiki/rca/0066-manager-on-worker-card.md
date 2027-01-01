# 0066: the manager task line named a card a worker was pinned to
<!-- Index: RCA 0066: manager task line named pinned worker card #1199 || fixed in #4163, part of #1728 -->

Found: 2026-12-29, planner draft dl-c0bf2ce9. Part of #1728.

## Symptom
The manager task line "#1199 Posting evidence-tagged reply to the chat thread" was set at 15:50:38 and again at 16:20:29 CST. claude6 had been pinned to #1199 since 14:47:48 CST. User rule (chat, 17:52 CST): managers work only on manager cards, workers only on worker cards (decisions 0123, 0139).

## 5 whys
1. Why did the line name #1199? A writer set it; the .task file had no "by" mark, so it was not the task-line timer (it marks TASK_BY=timer, #4001). It was tools/doing by hand, or the secretary focus_board writer.
2. Why did tools/doing accept it? Its guards (#818, #838) look at labels, Agent and fresh task lines. #1199 also carried the manager label, so the worker-card guard passed. claude6's own task line was no longer fresh.
3. Why did the timer script not catch it either? write-task-line-from-transcript.py only asks tools/doing and the board snapshot. Neither reads STATE_DIR/PIN/.
4. Why did a card have both manager label and a pin? pin-worker never checked labels.
5. Why was it never noticed? No check connects the pin files to task lines; the two lists were kept apart.

## Options (rule 7)
Reddit: not asked; the fix is internal state. A: only check labels (fails here: the card had the manager label). B: check the pin files in every writer (chosen). C: delete the pin when the manager takes the card (hides the conflict).

## Fix (#4163)
- record-claude-status.py pinned_holder(N) / `--pinned N`: the worker, other than me, whose STATE_DIR/PIN file holds N.
- tools/doing refuses such a card, exit 1, `--take` does not apply. The timer's write() refuses it before calling doing.
- tools/pin-worker refuses a card with the manager label (fails open when labels cannot be read).
- Not done: the focus_board writer in tools/secretary (#4148 holds that file): a later card.
- Test: tests/test_task_line_refuses_pinned.sh; mutants that drop either check fail.

## Addendum (#4292): the label stayed on the assigned user card
- #1199 got the manager label 26 s after creation and kept it after claude6 was assigned. The writer is `tools/board adopt` (#990): run by the manager, it adds manager to any open issue with neither worker-ok nor p0-of-N (opt-out rule #830/#901). The user files a card, the manager adopts it onto the board, adopt labels it manager.
- Do new user cards still get it? Yes: adopt is unchanged, so every new user card still gets manager on adoption. That is the rule (#830), and the manager then hands it off by relabel. This card does not change it.
- Consequence of #4163: assign-worker refused manager-labelled cards, so a user card could not be assigned or re-assigned.
- Fix: decision 0292. assign-worker refuses only manager + by-claude (the manager's own cards); for a user card it removes manager (same act as route-act relabel) and posts one note. show-session-facts lists any assigned card that still has manager ("assigned card #N has the manager label: tools/route-act relabel N").
- Test: tests/test_assign_worker_user_card_manager_label.sh; dropping the user-card branch or the facts check fails it.


## Addendum (#4708, dl-01244545): the secretary hand-off line
- Symptom: manager-rules.log showed rule:worker-card for '#4446 reading your comment' (22:02 CST 2026-12-30) and the same for '#3998' (14:12 CST). The manager did nothing wrong: the secretary wrote that line.
- Why 1: focus_board in tools/secretary writes '#N reading your comment' with the card the comment is on, a worker's card.
- Why 2: the not_mine() guard (#763) only reads the board snapshot and QA file; a card with no {claudeN} tag there, or an unlabelled one, passes.
- Why 3: the fallback for run items, QUEUE_CARD = 700, is closed and unlabelled, so run hand-offs broke the same rule.
- Why 4: the writer and the watchdog used different tests for "a card I may name": the watchdog reads labels, the writer did not.
- Fix: SECRETARY_CARD (env, else board.env; an open manager-labelled card) replaces QUEUE_CARD. hand_line names the item's card only if gh says it is open with the manager label; else '#S reply on #N', '#S gsu run result: ...' or '#S worker flag #N: ...' (at most 60 chars). `secretary status` (the heartbeat) appends 'hand card #S closed' or 'not manager'. The watchdog rule is unchanged (kept strict).
- Test: tests/test_secretary_handoff_card.sh (also runs each line through check-office.py rule_breaks). Mutants that skip the label check or keep 700 fail it.

## Addendum (#4885, dl-d9ed7f8a): the unlabelled case
- Symptom: rule:worker-card fired twice on 2026-12-30 (#3998, #1728); the watchdog saw it only after the fact.
- Why 1: tools/doing refused assigned and tracking cards, but a card with no manager label (unlabelled, user or worker-ok) passed.
- Why 2: the watchdog tests labels; the writer did not (same split as #4708).
- Fix: tools/doing, for the manager (not claude2..9, not --take), reads the labels it already fetches and refuses when manager is missing; hint: board add Now "TASK (part of #N)" --manager. gh down: warn, go on.
- Test: tests/test_doing_manager_label.sh; dropping the check fails it.
- Proof signal: rule:worker-card count in manager-rules.log stays 0 for 24 h.
