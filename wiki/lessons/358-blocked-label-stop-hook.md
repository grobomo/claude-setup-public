# Lesson: an instruction that says "do X" needs a signal the checker can read (#358)

The Stop hook told Claude to "leave the card in Queued with a comment saying why", but the hook only reads the board snapshot, where a comment is invisible. Every stop stayed blocked until the 8-block cap. The fix is a label (`blocked`) that `tools/board list` writes into the snapshot as `{blocked}`, so the hook can see it.

Two details: the hook reads the trailing `{tags}` as tokens (not `endswith`), because tags now stack (`{claude2} {worker-ok} {blocked}`). And a board move drops `{blocked}` from the snapshot (lesson #307: a stale tag that hides a card fails silent; a dropped one fails loud).

Also: this card's hook tests fail under `claude -p` (the hook skips headless parents, #84). Run them detached: `setsid -f bash -c "bash TEST > OUT 2>&1"`.

Check: for every "leave a note" rule, ask which program reads the note, and in what form.
