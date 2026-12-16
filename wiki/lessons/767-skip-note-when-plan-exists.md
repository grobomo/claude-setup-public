# Lesson: before telling someone to write a plan, check the merge did not bring it (#767)

tools/deploy-main posted "write a gsu plan" on card #754 although wiki/queue/754.steps came in the same merge. The approval queue already covered the card, so the note was noise and made a secretary item. The fix asks git for `$new:wiki/queue/N.steps` per named card and drops those cards before posting. When every card is dropped the set id is still recorded, so the next 5-minute run does not post. The tests cover both ways: with the steps file nothing posts (and stays quiet on the next run), without it the note still posts, and a mix notes only the card without a plan.

Check: a notifier that says "do X" should first test whether X is already in the change it reports on, and its dedupe record must be written on the skip path too.
