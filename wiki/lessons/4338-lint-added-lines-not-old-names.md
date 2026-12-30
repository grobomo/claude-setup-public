# Lesson: a lint that lists old names cannot stop new ones; check the lines a PR adds (#4338)
Topics: workers shell-and-scripts

The retired-word test (#3950) lists old identifiers, so new names such as PIN_TOPICS passed CI. tools/check-added-pin-words matches a pattern against only the added lines of the diff, so old text is never blamed and new names are caught. Gotcha: an empty conf prefix maps a command to every PR, so the check runs even when no related file changed.
