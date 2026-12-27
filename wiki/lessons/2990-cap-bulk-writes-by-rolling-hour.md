# Lesson: a batch job that writes to GitHub needs its own per-hour cap, or one due spike eats the shared write limit (#2990)
Topics: github

When a change makes many rows come due at once (#2825 stopped pushing watch dues out), a loop with no cap does all the writes in one run. Each qa-close is about 3 writes, so 154 due in an hour nears GitHub's limit for every tool. Fix: sort oldest first, count actions in a times file over a rolling hour, leave the rest due, and stop on the first failed call so its row stays.

#3394: a count cap alone is not enough when other tools share the login. Raising 60 to 120 closes an hour would add about 180 writes (3 per close) to about 370 already used, over GitHub's 500 content requests an hour. qa-close now also counts the last hour's content writes in calls.tsv and stops before 400. Source: https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api
