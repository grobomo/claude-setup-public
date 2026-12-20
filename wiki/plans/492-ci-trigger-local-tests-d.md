# Plan #492: CI triggers on tools/local-tests.d/**
<!-- Index: CI triggers on tools/local-tests.d/** || applied, #492 -->

Status: done 2026-12-15 (test-modules.yml paths holds tools/local-tests.d/**).

Why: #489 moved the test list into `tools/local-tests.d/*.conf`. `.github/workflows/test-modules.yml` (`on.push.paths`) lists `tools/local-tests.conf` but not the new dir, so a push that only adds a conf file runs no CI.

Change (manager applies it; a worker token cannot push under `.github/workflows`, see lessons/337-worker-token-no-workflow-scope.md): add `"tools/local-tests.d/**"` right after `"tools/local-tests.conf"` in `on.push.paths`. Keep the old entry until #489 is merged everywhere.

Apply:

    sed -i 's#"tools/local-tests.conf",#&  "tools/local-tests.d/**",#' .github/workflows/test-modules.yml

Check: load the file with `yaml.safe_load`; `on.push.paths` must contain both entries. Proven in CI once both PRs are merged: the next conf-only push runs CI.
