# tools/

Scripts for the manager and workers. Each script's docstring has full usage.

## build-merge-batch (#1394)

Phase 1 of wiki/plans/batch-merge-train.md. Builds a batch of up to K approved PRs as squash commits on origin/main and records a token.

    tools/build-merge-batch N...
    tools/build-merge-batch --max K
    tools/build-merge-batch --from F
    tools/build-merge-batch --push

Dry run by default: builds, prints, pushes nothing. With --push it pushes batch/M12 and opens a DRAFT PR "batch: #a #b". The token is STATE_DIR/merge-batch/M12.json (base, prs with head and tree, tree, branch, pr). A PR joins only with a manager OK on its head, green finished CI and no "changes" auto-review. A conflicting PR is dropped. Test: tests/test_build_merge_batch.sh.
Batch merge (#1463): `hand-merge-pr N --batch TOKEN` merges a PR under a batch token (see its docstring); refusals and the T_i stop file are tested in tests/test_hand_merge_batch.sh.
Moved main (#1557): `hand-merge-pr N --wait [ROUNDS]` (default 3) waits for the new head's CI after update-branch (not under the merge lock) and merges in the same call; stops on red CI, a head that is not a main merge, a timeout or ROUNDS used up. Tested in tests/test_hand_merge_wait.sh.
Batch sweep (#1496): `route-merge-green-prs` calls `merge_batch_sweep.tick` before its per-PR loop. 2+ approved, green, behind-main PRs -> one batch via `build-merge-batch`, bisect state in `STATE_DIR/merge-batch/bisect.json`, merges via `hand-merge-pr --batch`. Tests: tests/test_merge_batch_sweep.py.
Priority hold (#1549): after 3 rebuilds of the same PR set the sweep writes `STATE_DIR/merge-batch/PRIORITY` (`tools/merge_priority.py`); for up to 45 min `hand-merge-pr` (exit 3) and the sweep's single merge wait for PRs sharing a file with the batch. Removed when the batch lands, fails, or expires.
