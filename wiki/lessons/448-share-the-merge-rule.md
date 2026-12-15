# Lesson: a second reader of the same data needs the same merge rule (#448)

The app's status line merges one Claude's files across status dirs (newest step, newest task). The Now rule (`--now`) read each dir alone, so a task in one dir and a fresh step in another never met, and the card showed in the status line but not in Now. Fix: `now_numbers` merges the same way.

Check: test_record_claude_status "now split dirs" fails on the old code. Better still: one shared function for both readers (not done here: the app imports the hook file only for `now_numbers`; sharing the merge is the next step).
