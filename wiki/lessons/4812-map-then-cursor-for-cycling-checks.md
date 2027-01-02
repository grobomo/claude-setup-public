# Lesson: generate the list of things to check and keep a cursor, so small runs cover everything (#4812)
Topics: workers

Build the check list from the code (routes) plus a small hand file for what a scan cannot see, and fail a test when the committed list is stale: new areas then join without anyone remembering. Store the cursor after the slice is built, by atomic rename, so a crash repeats and never skips. Gotcha: the route regex must stop at do_POST or POST paths leak into a page map.
