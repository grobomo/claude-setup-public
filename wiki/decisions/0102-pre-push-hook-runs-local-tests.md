# 0102: A tracked pre-push hook runs run-local-tests
<!-- Index: 0102: pre-push hook runs run-local-tests || accepted -->

Status: accepted

## Context
#1106: 10 of the last 20 failed CI runs (2026-12-17) were errors that
tools/run-local-tests already catches: orphan tests and shellcheck
warnings. "Run it first" was only written in a how-to; nothing enforced it.

## Options
1. Wrapper script around `git push`: workers call `git push` directly and
   bypass it; gh and tools push too.
2. pre-commit framework: a Python dependency to install per worker and a
   second config that duplicates tools/local-tests.d. It would run
   shellcheck its own way, without the RAM cap (#887).
3. Tracked `.githooks/pre-push` plus `core.hooksPath .githooks`: git
   runs it on every push, no dependency, the test map stays in
   tools/local-tests.d.

## Choice
Option 3. The hook feeds run-local-tests the files in the pushed range
(remote sha..local sha, or origin/main...local for a new branch). A
failure prints the FAIL lines and blocks the push. A missing runner
prints a message and allows the push (never a crash). tools/enable-pre-push-hook
sets core.hooksPath, idempotent; tools/setup-worker-account calls it when
it clones, and the worker prompt (tools/route-start) tells each run to call it,
which covers clones made before this change.

## Why
Standard git feature, nothing to install, one test map. Cost: a run is
about the time of the changed files' suites (measured in the PR).
Bypass: `git push --no-verify`; git skips the hook, so a bypass cannot be
logged by the hook. CI still runs the same checks, so a bypass costs a
round trip, not a hole.
Sources: git docs (githooks, core.hooksPath); research on Reddit/Stack
Overflow was not possible from a worker (no access).
