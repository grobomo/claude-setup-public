# Lesson: killing `flock CMD` leaves CMD holding the lock (#332)

A test held a lock with `flock FILE sleep 600 &` and "released" it with `kill $!`. That killed flock but not its `sleep` child, which kept the lock, so the "lock free" check never saw a free lock. Kill the child too (`pkill -P $!`, then `kill $!`).

Check: after the release, `flock -n FILE true` must succeed; the test "lock free -> manager:down" proves it.

Second point: the first mutation run left two mutants alive (`all` -> `any`, and the age-stripping regex). A test was missing for each; adding it is what a mutation run is for.
