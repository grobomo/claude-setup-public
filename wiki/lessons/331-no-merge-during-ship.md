# Lesson: do not merge a worker PR while your own ship is running (#331)

`tools/ship` builds its commit from the local tree and pushes it as the new main. Merging a worker PR while the ship waits on its tests moves main underneath it: the push is refused ("Update is not a fast forward", HTTP 422), and the local tree must be synced with the merged PR and shipped again (about 10 minutes lost). The refusal is the safety net that stops the ship from reverting the merged PR; do not work around it with a force push.

Check: before `gh pr merge`, look for a running ship (`pgrep -af tools/ship`). If one is running, wait for it, then merge.
