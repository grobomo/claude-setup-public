# 0096: bound the extra fix runs past MAX_FIXES (#1065)
<!-- Index: 0096: Bound the extra fix runs past MAX_FIXES (#1065) || accepted -->

Status: accepted

## Context
RCA 0029 (#1063): a worker PR got about 12 fix runs in 8 h, because
every newer "changes" review started one more run past MAX_FIXES=2
(#374, #547) with no upper limit. Each round was a CI guess about
browser layout (workers have no browser, #694).

## Options
- A. Bound the extra runs; past the bound a secretary item says take
  over or split the card.
- B. An "OLD PR" worker-alarm line (shows it, does not stop it).
- C. Give workers a browser (#694, a bigger job).

## Choice
A, with MAX_EXTRA = 3: at most MAX_FIXES + MAX_EXTRA = 5 fix runs per
PR. A merge conflict is still a rebase run (MAX_REBASES), not counted.

## Why
It is the smallest change that removes the unbounded loop. The manager
still gets the PR back (one item, "take over or split"). B and C stay
open as separate cards. To change the bound, edit MAX_EXTRA in
tools/route-cards-to-workers; a new decision supersedes this one.
