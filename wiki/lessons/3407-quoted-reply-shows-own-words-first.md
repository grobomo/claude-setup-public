# Lesson: show the user's own words before a long quote (#3407)
Topics: security workers

A reply that quotes a post with 40 `>` lines hid the one question the user typed under it. `secretary show` now prints "USER WROTE (not the quote):" and the non-quote lines first.

- Truncating a body at N chars keeps the quote and loses the new text: pull the user's lines out first.
- A body with no `>` line is printed as before.
