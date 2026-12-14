# Lesson: a signal the checker reads from a cache must update that cache when it is set, not on the next refresh (#410)

Lesson #358 gave the Stop hook a readable signal: the `blocked` label, shown as `{blocked}` in board-snapshot.txt. But the hook told Claude to set it with a raw `gh issue edit N --add-label blocked`. That changes GitHub only; the snapshot learns it at the wake timer's next full `tools/board list` (up to 15 min). Meanwhile every stop listed the same cards again, so the manager looped (seen on #405/#406).

Fix: one command, `tools/board block N "why"`, does all three parts of the action: posts why (secretary), adds the label, and tags the snapshot line `{blocked}` at once. The hook now names that command, not raw gh. Same pattern as `board move`, which already updates the snapshot itself (`snapshot_set`).

Also (repeat of #249, #258, #312, #351, #363): I made a mutation backup with a fixed name, `/tmp/board.bak`. Another account's file already had that name, so `cp` failed and the "restore" copied their old tools/board over mine. Use `BK=$(mktemp)` every time; reading a lesson does not stop a habit, so build the safe form into the command you type.

Check: for every instruction "run X so the checker sees it", run X, then run the checker straight away (no refresh in between). The test for #410 does exactly that: K4 blocks a card, K5 runs the hook's own parser on the snapshot.
