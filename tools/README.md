# tools/

Scripts for the manager and workers. Each script's docstring has full usage.

## build-merge-batch (#1394)

Phase 1 of wiki/plans/batch-merge-train.md. Builds a batch of up to K
approved PRs as squash commits on origin/main and records a token.

    tools/build-merge-batch [--max K] [--from FILE] [--push] [N...]

- Dry run by default: builds, prints, pushes nothing.
- `--push`: pushes batch/M12 and opens a DRAFT PR "batch: #a #b".
- Token: STATE_DIR/merge-batch/M12.json (base, prs with head and tree, tree, branch, pr).
- A PR joins only with a manager OK on its head, green finished CI and no "changes" auto-review. A conflicting PR is dropped.
- Test: `bash tests/test_build_merge_batch.sh`.
