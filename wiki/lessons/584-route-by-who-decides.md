# Lesson: route an automated proposal to the column of whoever decides it (#584)

The daily reflection put every proposal in "Waiting on user" with a yes|no ask, but decision 0069 says the manager decides process changes. Each proposal cost the user a question they should never see. Automated output must name its decider first, then pick the column (Queued for the manager) and drop the ask. Change the plan and README text in the same PR, or the docs keep describing the old route.

Check: the test fakes the board and asserts every added card is in Queued, ends with the manager line, and has no "ask:" or "yes|no".
