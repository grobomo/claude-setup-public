# Lesson: a gate that blocks a PR must judge only what the PR can change (#4693)
Topics: workers testing

A whole-file scan flags old lines the worker cannot fix, so fix runs loop. Compare to the merge base per line and list old hits as info. Gotcha: a test whose PR head is also main's tip has nothing new; branch off main in test repos.
