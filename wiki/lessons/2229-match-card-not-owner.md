# Lesson: save work by card number, not by worker name (#2229)
Topics: workers shell-and-scripts

A second worker on a card sits on the first worker's branch (OWNER/CARD-x). Matching only "$worker/$card-" called that "clean" and lost the work. Match the card, end the number at the dash (207 is not 2076-x), and in a mutation test use a tracked change: an untracked file is "clean" either way and hides the bug.
