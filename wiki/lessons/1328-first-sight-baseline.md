# Lesson: a "new since last id" poller needs a first-sight baseline (#1328)

With no stored last id, "everything is new" would answer the whole old thread. Record the top id on first sight and print nothing. Gotcha: a comment made inside the first tick is missed; fine at a 5 s loop.

Topics: testing shell-and-scripts
