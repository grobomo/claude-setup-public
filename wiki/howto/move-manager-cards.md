# Move manager cards to the manager repo (B9c, #1693)
<!-- Index: Move manager cards to the manager repo (#1693) || one-time, dry-run first -->

Part of the pipeline rebuild (plan: wiki/plans/pipeline-rebuild-1420.md, B9c).
`tools/move-manager-cards` files every open card labelled `manager` in the
worker repo into the manager repo, and links the old card to the new one.

1. Set `MANAGER_REPO=OWNER/NAME` (env or board.env, see tools/board_repo.py).
   If it is unset or equals the worker repo the tool stops with exit 2.
2. Dry run (the default): `tools/move-manager-cards`. It prints one line per
   card and changes nothing.
3. Apply: `tools/move-manager-cards --apply`. For each card it creates an issue
   in the manager repo (same title, body plus a "Moved from OWNER/REPO#N"
   line) and comments "Moved to OWNER/REPO#N" on the old card (full ref).

Re-runs are safe: a card whose comments already hold a "Moved to" line is
skipped, so nothing moves twice. If the issue was filed but the link comment
failed, the tool says so on stderr and exits 1; add the comment by hand
before re-running, or that card is filed again.

It does not close the old card, copy labels, or remove the router's label
hold. Those are later steps. Test: tests/test_move_manager_cards.sh (a gh shim
fixture, never the real repo).
