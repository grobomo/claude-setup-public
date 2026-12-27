# Lesson: grep the output path for the line you add; it may already exist (#3408)
Topics: testing workers

The card asked for an Evidence line at the end of the L2 reply. My first try appended a new one, and the test showed two: `say_l2` already adds `Evidence: REF` (#2165). The fix was to extend that line with the sha, not add a second.

- Rule: before adding output, grep the function that sends it for the same label.
- Check: assert the exact last line of the sent text, not just that it contains the text; a "contains" check would have passed with the duplicate.
- Guard: only a sha from the list the model was shown is cited, so a made-up sha never becomes evidence.
