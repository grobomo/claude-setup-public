# Lesson: name each hand chore with a regex and count it before building a tool for it (#4580)
Topics: tools

2935 of 11063 manager tool calls fell into other-bash, a bucket nobody can automate because it has no name. Splitting it with one regex per chore (first hit wins) and counting calls and minutes shows which chore to automate first.

Check: `bash tests/test_count_hand_chores.sh` prints ok; other-bash stays under 10 percent of calls on the fixture.
