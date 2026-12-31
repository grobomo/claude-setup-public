# RCA: a primary hit with nothing spent blocked every gh call (#4577)
<!-- Index: RCA: unseen primary hit blocks REST || fixed in #4577, part of #1728 -->

Found: planner draft dl-74bbb616. Part of #1728. Read from the code at main (tools/gh_limit.py note_hit), not a live run.

## Symptom
A primary rate-limit answer where `gh api rate_limit` showed no resource at 0 fell to the old path: write the shared blocked-until mark and sleep. Every gh call (REST and GraphQL) then waited, though most such hits are GraphQL points that rate_limit does not show yet.

## 5 whys
1. Why did REST calls wait? The shared blocked-until mark stops all gh calls.
2. Why was it written? note_primary returned False when nothing showed as spent, so the secondary path ran.
3. Why that path? #3560 only handled a spent resource; the unseen case kept the #792 behaviour.
4. Why was nothing seen? GraphQL points can run out between the answer and the rate_limit read, and the hit log did not say primary or secondary, so nobody could tell.
5. Why no test? GL35 pinned the old sleep as correct.

## Options
Reddit: not asked (internal state). A: no block at all (the next call hits the limit again). B: shared block shorter (still stops REST). C: block only GraphQL for GH_LIMIT_UNSEEN_S (default 900) (chosen).

## Fix
- note_primary writes blocked-graphql when rate_limit worked and nothing is spent; REST keeps running. A failing rate_limit still blocks core for 60 s.
- hits.tsv gets a 4th column, primary or secondary; gh-limit-check prints both counts.
- Tests: GL35, GL35b. Mutant: also write blocked-until; GL35 fails.
- Proof signal: gh-limit-check --top over one hour after deploy shows which callers spend the GraphQL points.
