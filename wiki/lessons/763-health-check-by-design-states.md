# Lesson: a health check must know every by-design state a card can be in (#763)
Topics: testing board-and-github

A check that compares two views (task lines vs board) false-alarms whenever a legal state looks like a mismatch. Here: a split run names a P0 card outside Now, and `board block` labels a card but leaves it in Now. List each by-design state, give each a test, and keep one real failure test so the check still bites.
