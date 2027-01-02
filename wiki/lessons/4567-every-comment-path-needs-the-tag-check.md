# Lesson: a rule about comments must cover every command that posts one, not just `gh issue comment` (#4567)
Topics: board-and-github testing

`gh issue close --comment` and `gh pr close --comment` post a comment too. The #1207 tag check scanned only `(issue|pr) comment`, so `board drop` posted a bare `[L4]` and 26 drops came back as 26 secretary items. When a check guards an output, list every way that output is produced (here: comment, close --comment, review --body) and test each.
