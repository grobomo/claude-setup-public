# Lesson: build the agreed plan, not your reading of a title (#703)

The card had a title and no readable body, so the first run guessed: close the open gsu ask from the watcher with `say --withdraw`. The real plan (a comment on the card) was different: a plan names the cards it applies in a `Covers: #N` line, deploy-main comments on that card instead of opening a twin, and the watcher moves covered cards after a good run. The guess also risked closing a question the user still had to answer.

Two rules: (1) when a card's text cannot be read, FLAG it and do not code a guess; the plan comment is the spec. (2) A watcher that only reads logs must not answer asks on the user's behalf: it moves a card or comments, and leaves open asks alone.

Check: a plan with no `Covers` line must change nothing (test V4); an open ask must never get `--withdraw` (test V5).
