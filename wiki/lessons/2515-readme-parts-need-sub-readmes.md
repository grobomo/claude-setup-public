# Lesson: a parts test must walk each folder's own README, and a "- `cmd`" check line counts as a bullet head (#2515)
Topics: workers testing

The README parts test reads every line that starts with "- `" as a part name. A "Check it worked" bullet such as "- `bash tests/x.sh` passes" then fails as a stale part. Start such bullets with a word ("Run `...`"). Run one check per folder that has its own README, with its own override variable, so a mutation can hit each.
