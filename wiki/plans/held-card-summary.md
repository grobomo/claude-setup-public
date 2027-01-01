# Plan: topic summary on the held card (#4656)
<!-- Index: Held-card topic summary || clock job, deterministic -->

Goal (#1728): the user cannot read the manager transcript on a phone, so a clock job posts a short summary on the card of the manager's task line.

Design:
- tools/extract-transcript-topics reads new lines of recent transcripts (mark file, name -> lines read) and keeps only Bash calls: `tools/doing "#N ..."` lines, delegate keys (dl-xxxxxxxx), named #N. No model call: deterministic, free, testable.
- Output at most 8 lines: Doing / Done / Filed / Named. No paths, secret-looking words dropped. Exit 3 = nothing new = no post.
- modules/clock/user-jobs-fast.d/summarize-held-card-topics runs every 30 min and posts through tools/secretary say with the "L4 service" voice (#4456), which the claim gate exempts, so the quote form is not needed. Marks are saved only after a successful post.

Not done (split): a run at session end; the 24 h proof (needs the live clock); research notes (see the PR, Reddit is asked via the broker).
