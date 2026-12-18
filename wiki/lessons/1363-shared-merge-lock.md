# Lesson: two mergers of one branch need one shared lock, held only around check-and-merge (#1363)

On 12-18 the merge sweep and the manager's hand-merge train each had their own lock. The train waited about 20 min for CI, then found "main moved" every time; it merged nothing in 1.5 h (#1342).

- Put the lock path in one helper (`tools/merge_lock.py`) so every merger opens the same file.
- Hold it only around "is main unchanged? then merge". Holding it across a CI wait would block the other merger for 20 min.
- The frequent, automatic merger takes it non-blocking and skips to the next tick; the rare, human-started one waits.
- Check: hold the file with `flock FILE sleep 3 &` in a test and see the sweep skip and the hand merge wait.

Topics: workers shell-and-scripts
