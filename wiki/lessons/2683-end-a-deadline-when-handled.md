# Lesson: a deadline nobody can meet is pain noise; end it when the item is handled (#2683)
Topics: workers testing

Shadow mode created a hub deadline per reply item but never met it, so the clock raised deadline-late pain for all of them and hid real cases. Fix: when the old system has acted or a draft exists, fire the deadline (the clock skips non-pending ones) and close its old cases. No new deadline state was needed: "fired" already means "stop checking". **Lesson:** when a job creates a timer, give it the step that ends the timer.
