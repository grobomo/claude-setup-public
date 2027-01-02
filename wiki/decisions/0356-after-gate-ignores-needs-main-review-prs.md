# Decision 0356: the After: gate ignores needs-main-review PRs (#5063)
<!-- Index: Decision: After gate vs needs-main-review PRs || #5063, extends 0346 -->
Topics: workers board-and-github

## Context
RCA 0249: #4883 waited on PRs that only a hand review (which #4883 automates) can move. Decision 0346 (A, B) ignores cycles named in PR bodies; this one is not named anywhere.

## Options
- A: ignore an After: PR whose auto-review at its current head is needs-main-review (lesson 3769 idea: a PR that waits on outside action cannot conflict soon). Fail closed.
- B: only lower the 2 h stall note (#5040) to lift; rejected, a timer guesses, the verdict is a fact.
- C: the 2 h stall note from 0346 option C: already built in #5040 (once per Blocked: comment); no change.
- D: a wait-for graph: rejected in 0346.

## Choice
A, in unblock-cards cycle_prs, so after_pass and unblock both use it. Only the exact verdict needs-main-review counts, read from the saved review of the current head (same files as route-cards-to-workers review_refuses_ok). No file, an old head, or an unreadable file keeps the hold.

## Why
Smallest rule that frees the deadlock. Risk: the ignored PR may later conflict; the file-overlap check on the card's own PR still runs in CI. Research: no Reddit access here (Reddit-query lines in the PR body). Not looked up further; the one-rule fix mirrors 0346 and lesson 3769.
