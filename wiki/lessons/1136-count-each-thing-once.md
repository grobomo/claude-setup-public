# Lesson: when one digest lists several duties, partition the source so nothing is counted twice (#1136)

The manager-down digest reads one secretary queue and one board list for five duties. A refused-PR alert is both "secretary queue" and "refused PR", and a flagged card is also a Queued manager card. The first draft would have shown both lines with the same item. The rule set now puts every item in exactly one duty (refused, protected, rest; flagged before Queued), and a test checks the split.

Check: for each new count line, can one item show up in two lines? Write the test with one item per line and assert the totals.
