# Lesson: a tool that files cards for workers must also give them the label the router routes on, and its test must check that argument (#4561)
Topics: workers board-and-github

The user-key filer (#4447) made a card per request but with no label, so under a P0 the router skipped every one. "A card exists" is not the goal; "a worker can start it" is. Test the routing arguments (`--label`), not just that the add ran. See wiki/rca/0124-user-key-cards-unlabeled.md.
