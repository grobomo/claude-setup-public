# Lesson: a hold meant to avoid file conflicts should test the files, not wait for the other PR to end (#4582)
Topics: workers board-and-github
<!-- Index: Lesson: lift an After: hold when no file is shared (#4582) -->

When a rule exists to prevent a specific harm (merge conflicts), check that harm directly and fail closed on doubt: gh lists at most 100 files per PR, so 100 files means "list may be cut", keep the hold.
