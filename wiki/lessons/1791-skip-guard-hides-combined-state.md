# Lesson: a skip guard written for one flag at a time silently drops rows where two flags are set together (#1791)
Topics: router testing

The orphan send-back guard skipped any PR with a `fix` value, so a PR with both a send-back and a merge conflict matched neither the send-back path nor the conflict-adopt path and waited forever. When a guard lists exclusions, add a test row for each combination of the states it reads, not only each state alone.
