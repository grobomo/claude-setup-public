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
