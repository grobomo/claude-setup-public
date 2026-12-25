# Lesson: close a handed-off item only when a reply is seen on GitHub (#3063)
Topics: board-and-github testing

`secretary taken` used to close an item at once, so a desk that never posted left the user unanswered with no trace. Now the item is 'taken' and, after 30 min, `check_taken` looks for a comment that ours() accepts after the item was created: found -> done, none -> waiting with a note, gh error -> stays taken (never close or reopen on a failed check).

Check: tests/test_secretary_desk.sh D8-D12 (fake gh via the GH variable).
