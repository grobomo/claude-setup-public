# 0292: Assigning a user card removes its manager label
<!-- Index: 0292 Assigning a user card removes its manager label || accepted, amends the #4163 refusal for user cards, part of #1728 -->
Topics: workers board-and-github

## Context
#4163 made tools/assign-worker refuse any card with the manager label. #1199 is a user card; board adopt (#990) gave it manager 26 s after creation, and it kept it after a worker was assigned. Re-assigning after a wipe would have failed, and route-start --fix refused the worker's runs (RCA 0066). The user: a user card should not be labelled manager. Decisions 0123 and 0139: the manager's own cards are filed by tools/board add, which always sets the by-claude label (and, with no manager repo, manager).

## Options
1. Keep refusing: the user must run route-act relabel by hand each time.
2. Remove the label for every card: would hand a manager card to a worker (breaks 0123).
3. Refuse manager + by-claude (the manager's own); for manager without by-claude (a user card) remove the label as route-act relabel does, post one card note.

## Choice
Option 3. If the label cannot be removed, assign-worker refuses. Labels unreadable still fails open (as in #4163).

## Why
The user assigning a card is the decision that it is a worker card. by-claude is the one marker a card has when filed as the manager's own; no new state. Amends only the user-card part of the #4163 refusal.
