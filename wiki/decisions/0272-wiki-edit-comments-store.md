# 0272: store wiki edit comments in one file per page (#3987)
<!-- Index: Wiki edit comments store || one comments file per page, keyed by commit sha -->

Topics: wiki-and-docs comms-app
Status: accepted

## Context
The user wants Wikipedia-style history on wiki pages: who changed what and when, plus comments on edits (part of #1728). The history itself comes from `git log --follow`. Open question: where do the comments live?

## Options
1. `git notes` on the commit. Official docs: notes add text to a commit without changing it, live under a separate ref, and concurrent edits can conflict (https://git-scm.com/docs/git-notes). Notes are not pushed or fetched by default, and a rebase or squash merge (what the router does) creates new commit ids, so notes are orphaned unless copied.
2. One comments file per page, e.g. `wiki/comments/PAGE.jsonl`, one JSON line per comment: commit sha, author, time, text. Append-only, reviewed in PRs like any page.
3. A database in the app. Not in git, so not backed up or published with the wiki.

## Choice
Option 2.

## Why
- Survives squash merges: key by the short sha of the commit AND the card number; the viewer falls back to the card number when the sha is gone.
- Plain text, diffable, appended in a PR: same review path as all wiki content.
- No special git setup on each clone (notes need refspec config).
- Cost: a comment is itself a commit, so it appears in history; the history list hides commits that only touch wiki/comments/.

## Research (rule 7)
- Reddit: not reachable from a worker. Reddit-query lines are in the PR body.
- Stack Exchange: the search tool blocks stackoverflow.com and serverfault.com for this agent, so it was not checked.
- Web search "git notes vs comments file": only the official git-notes docs came back (link above); no practitioner comparison found. Community opinion is therefore unchecked; the choice rests on the documented notes behaviour.
- Existing projects: none found that match; not adopting any (rule 6 not triggered).
