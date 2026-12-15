# Lesson: a rule that auto-adds a card to Now must skip cards with an ask out (#573)

Board sync-now moved a P0 card to Now even while it sat in Waiting on user with a question open, so the user's pending answer was hidden and the card looked like active work. Any rule that moves cards on its own must first ask "is someone waiting on a person for this card?" and leave it where it is.

Check: test with a fake card that has an ask out; after sync-now it must still be in Waiting on user.
