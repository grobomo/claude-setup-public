# .githooks/

Git hooks for this repo (#1106). Git uses them once `core.hooksPath` points here.

- `pre-push`: runs tools/run-local-tests --pre-push on the files a push adds, so orphan tests and shellcheck warnings are refused before CI sees them. Waits at most 600 s for the test lock, then runs anyway.

Turn on (once per clone): `tools/enable-pre-push-hook` (idempotent). Never skip it with --no-verify.
