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
Batch sweep (#1496): `route-merge-green-prs` calls `merge_batch_sweep.tick` before its per-PR loop. 2+ approved, green, behind-main PRs -> one batch via `build-merge-batch`, bisect state in `STATE_DIR/merge-batch/bisect.json`, merges via `hand-merge-pr --batch`. Tests: tests/test_merge_batch_sweep.py.
Single merger (#1590, supersedes the #1549 rebuild count): every batch build writes `STATE_DIR/merge-batch/PRIORITY` with files `["*"]` (`tools/merge_priority.py`); for up to 45 min `hand-merge-pr` (exit 3) and the sweep's single merge wait for every PR outside the batch, so main does not move under it. Removed when the batch lands or fails, or expires. See decision 0137.
Canary (#1896): `tools/canary setup OWNER/REPO` finds or creates the test issue (label `canary`, private repo only) and writes `~/.config/claude-setup/canary.env`; `post [MIN]` posts a token due in MIN minutes; `check` exits 0 if a reply naming the token came in time, 1 late or none, 2 not yet due, 3 no setup. How-to: wiki/howto/run-the-canary.md. Test: tests/test_canary.sh.
