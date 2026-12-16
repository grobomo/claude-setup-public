# Lesson: find the real entry point before fixing (#798)

- Card said "PR-done comments enter the secretary queue". They do not: worker comments are tagged and the secretary skips them (`ours`).
- The real hand-over is the router's `review()` (auto-review, posts "changes"). It ran while checks were pending. Fix there.
- **Lesson:** grep for who consumes the signal, not the name the card uses.
- **Lesson:** router tests need two ticks: tick 1 adopts a PR into a review row, tick 2 can review.
