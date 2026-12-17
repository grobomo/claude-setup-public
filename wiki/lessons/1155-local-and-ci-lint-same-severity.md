# Lesson: a linter run locally and in CI must use the same severity, or "clean" means nothing (#1155)

PR 872: the worker reported "shellcheck clean" and CI went red with 18 findings. Both were right: run-local-tests uses `shellcheck -S warning` (#772), while the explicit CI steps in test-modules.yml run at the default (style) level, so info findings (SC2016, SC2086) failed only in CI. The fix is one rule in one place, not asking workers to run both.

Check: when a "clean locally, red in CI" report comes in, diff the two command lines (flags, version, file list) before sending the PR back.
