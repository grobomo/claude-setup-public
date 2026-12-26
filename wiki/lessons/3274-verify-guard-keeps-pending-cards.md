# Lesson: `board verify` keeps a Pending approval card whose steps file is still on main, so move it out first when its gsu steps passed (#3274)
Topics: board-and-github workers

- What happened: card #3274 asked approval-queue to run `board verify N --no-test` after a full gsu pass of a manager card. The card sits in Pending approval and its wiki/queue/N.steps is still on main (the retire PR opens after the move), so the #2698 guard in `board verify` prints "stays in Pending approval" and moves nothing.
- Rule: before calling a board command, read its guards for the column the card is in now. Here approval-queue runs `board move N Verify` first, then `board verify N --no-test REASON` (the QA watch).
- Check: tests/test_approval_queue.sh test 60c expects both calls.
