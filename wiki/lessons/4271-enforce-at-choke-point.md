# Lesson: enforce a rule at the one tool every adder calls (#4271)
Topics: board-and-github testing

The assign label is made by assign-worker but put on cards by tools/board add (called by the planner split). A check in board add covers every caller; one in assign-worker would have missed all four off-topic cards.
