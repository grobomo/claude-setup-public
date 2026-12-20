# Lesson: a cleanup of a state dir deletes only an allowlist of names, checks lstat, and skips what a live record points at (#1644)
Topics: shell-and-scripts
<!-- Index: Lesson 1644: safe pruning of a state dir || merge-batch tokens piled up -->

STATE_DIR/merge-batch/ gathered 82 token files: build-merge-batch wrote one per batch and nothing removed them.

The prune (tools/merge_batch_tokens.py, prune) is safe by construction, not by care:
- Allowlist, not denylist: only names matching `[0-9a-f]{12}.json`. STOP, PRIORITY, bisect.json and temp files never match, so a new control file added later is safe too.
- `os.lstat` plus `S_ISREG`: a symlink is never followed or removed.
- Skip the file a live record names (the `token` in bisect.json), whatever its age.
- Age far past the live window (24 h against a 2 h live token), so pruning can never change what counts as live.

Test: one case per rule, and a mutation (drop the bisect skip) fails it.
