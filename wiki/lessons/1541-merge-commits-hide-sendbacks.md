# Lesson: compare "is this ask answered?" with the newest real commit, not the head: a branch updater's merge commit is newer than every send-back (#1541)
Topics: workers board-and-github

A send-back counts as answered once the worker pushes after it. route-prs used the head commit's date for that, so an automatic "Merge branch 'main'" made every older send-back look answered and no fix run started (PR 1167, 3 h idle). Skip commits with 2 parents when picking the reference time; read the commit list only when a candidate ask exists, so the REST budget stays small.
