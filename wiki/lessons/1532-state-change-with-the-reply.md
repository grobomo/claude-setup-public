# Lesson: when a reply should change state, put both in one command (#1532)
Topics: workers board-and-github

The manager answered a worker flag with `secretary say`, but the card's manager label stayed, so idle workers could not take it (#1529). Two separate steps (reply, then relabel) means the second is forgotten. `tools/answer-flag` does both, and decides from the router's own flag log, not from the label, so a manager-owned card keeps its label.
