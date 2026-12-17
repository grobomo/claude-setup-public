# Lesson: an assert that cannot run here still needs a guard, and the PR must say it never ran (#971)

When the browser check exits 3 (node cannot exec, #694), a new browser assert is unverified. Add a text check that each assert is still present and has its limit and fail call, mutate each one with tools/run-mutation, and say in the PR that the real result is the CI run.

Gotcha: a mutation that swaps `fail(...)` for `pass` leaves the `if` line intact. Check for the fail call itself, not only the condition.
