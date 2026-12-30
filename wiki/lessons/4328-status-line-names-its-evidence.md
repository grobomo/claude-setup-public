# Lesson: a "live since" status line must name what went live (PR, hash, files), or a wrong one looks right (#4328)
Topics: workers deploy-and-services

A deploy log line proves main was deployed, not that a given PR changed anything deployable. Before saying "live", check the PR's files; a PR of docs and tests deploys nothing. Name the evidence in the line so a reader can check it, and say "unknown" when the source is down instead of guessing. See RCA 0094.
