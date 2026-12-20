# Lesson: a shared merge lock stops concurrent merges, not starvation (#1363)

On 12-18 the merge sweep and the manager's hand-merge train each had their own lock, so one could run update-branch or merge while the other was mid-merge. One shared lock (`tools/merge_lock.py`) prevents concurrent merges and update-branch under another merger. It does NOT stop the train starving: the train waits about 20 min for CI outside the lock, the sweep merges other PRs meanwhile, so main still moves and hand-merge-pr still says "main moved" (#1342). Starvation stays open: carry the manager OK across clean main-merges (#1317, #1334).

- Put the lock path in one helper (`tools/merge_lock.py`) so every merger opens the same file.
- Hold it only around "is main unchanged? then merge". Holding it across a CI wait would block the other merger for 20 min.
- The frequent, automatic merger takes it non-blocking and skips to the next tick; the rare, human-started one waits.
- Check: hold the file with `flock FILE sleep 3 &` in a test and see the sweep skip and the hand merge wait.

Topics: workers shell-and-scripts
