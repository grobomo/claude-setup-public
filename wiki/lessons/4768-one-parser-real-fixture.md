# Lesson: test a text parser with a real body copied from a card, not only a hand-made own-line fixture (#4768)
Topics: workers

Three copies of the "Why: planner draft KEY" regex were all anchored at line start and all their tests used a Why on its own line. A real body wrapped as one line (#4257) slipped past every one, and the key was filed three times. Keep one parser (tools/planner_why.py) and feed its test a line copied verbatim from the card that failed.
