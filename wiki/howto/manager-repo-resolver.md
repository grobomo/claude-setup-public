<!-- Index: Manager-repo resolver || board_repo.py helpers for the manager repo split (B9a, #1686) -->
# Manager-repo resolver

Part of #1420 (decision 0139). Code: tools/board_repo.py.

Set the manager repo in env `MANAGER_REPO=OWNER/NAME`, or a line
`MANAGER_REPO=OWNER/NAME` in board.env (untracked; same file as
`REPO=`). No names live in code.

- `full_ref(n)`: worker repo ref, unchanged.
- `manager_full_ref(n)`: ref in the manager repo.
- `is_manager_repo(ref)`: true only if set and not the worker repo.
- `resolve_bare(n, exists)`: bare #N to a full ref. In both repos:
  "" (refused).

Unset: all return the worker repo, so nothing changes until B9c.
Test: bash tests/test_board_repo.sh
