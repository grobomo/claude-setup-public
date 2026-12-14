# Lesson: a green PR head can hide red code commits (#271)

Workflows with `on: push` + `paths` run per push and diff against the previous commit. A wiki-only commit on top of a red code commit runs only the wiki checks, so the PR looks green. PR 43 and PR 40 merged that way and main went red. Fix: give check workflows a `pull_request` trigger (diffs against the base) and limit `push` to main. When reviewing, run `gh run list -b BRANCH` and look for any failure, not just the head's checks.
