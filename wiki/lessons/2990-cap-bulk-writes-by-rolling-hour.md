# Lesson: a batch job that writes to GitHub needs its own per-hour cap, or one due spike eats the shared write limit (#2990)
Topics: github

When a change makes many rows come due at once (#2825 stopped pushing watch dues out), a loop with no cap does all the writes in one run. Each qa-close is about 3 writes, so 154 due in an hour nears GitHub's limit for every tool. Fix: sort oldest first, count actions in a times file over a rolling hour, leave the rest due, and stop on the first failed call so its row stays.
