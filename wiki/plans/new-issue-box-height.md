# Plan: Create fits without scrolling (#176)
<!-- Index: New-issue box fits the screen (#176) || live -->

Status: done 2026-12-11 (#176; box later cut to 3 rows).

Ask (user, #176): "Make new issue details box slightly shorter so I can tap submit issue button without scrolling down."

Measured (CI screenshot, 390x844): the Create button ends at about 635 px. A phone browser's own bars take part of the 844, so on the phone it sat below the fold.

## Choice
Details box 8 rows -> 4 (about 90 px shorter). It still scrolls and can be dragged bigger; #179 (bigger comment box) is a separate card.

## Test
- NB1 (server test): help.js builds the box with rows="4".
- take-screenshots.py: in a 390x600 window the Create button's bottom is inside the window. Mutant rows="8" fails both.

## Undo
Revert the commit; restart the app.
