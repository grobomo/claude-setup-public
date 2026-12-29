# Lesson: an exit check must demand the positive "session closed" last line, not allow "skipped" as a tail (#3984)
Topics: testing

The exit check of an assisted run accepted a log ending in "session check skipped" or without any session line, so a run whose console session might still be open counted as done. The fix is to accept only "<final>" then "session closed" and to test each rejected tail (final alone, skipped, still open) with a log hashed by the chain rule, so only that part fails. See #3805 and #3654.
