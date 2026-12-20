# Lesson: when a default flips, pin the old value in the old tests and add new tests with the setting unset (#1583)

Topics: testing workers

Flipping REFRESH_CAP from 2 to 0 broke 17 older cases that silently relied on the default (they set up a disjoint file list but expected a refresh). Rewriting them all would hide what they test. Instead: `export REFRESH_CAP=2` once at the top (they still test a supported setting), and a new block that runs `unset REFRESH_CAP` so it proves the shipped default. A mutation (default back to 2) then fails only the new block.
