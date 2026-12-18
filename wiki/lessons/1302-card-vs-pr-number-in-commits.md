# Lesson: in a squash commit subject, the leading #N is the card and the trailing (#M) is the PR; never look up a card by grepping for bare #N (#1302)
Topics: workers board-and-github

Squash merges name commits "#CARD text (#PR)". PR and card numbers come from the same counter in different repos, so they overlap. Searching `git log --grep "#460"` for QA evidence on card 460 found commit "#661 earlyoom ... (#460)". That is PR 460, a different change. Several 24 h QA notes on 2026-12-17 described the wrong change this way.

Check: find a card's merge with `git log -E --grep "^#N "` (leading number only), and confirm the commit subject starts with "#N ".
