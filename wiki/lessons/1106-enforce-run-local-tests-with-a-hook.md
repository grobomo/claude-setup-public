# Lesson: a rule written only in a how-to is not enforced; a tracked git hook enabled by the setup script is (#1106)

"Run tools/run-local-tests first" sat in a how-to while half of the failed CI runs were errors it catches (orphan tests, shellcheck). Fix: .githooks/pre-push + `core.hooksPath` set by tools/enable-pre-push-hook from the worker setup and prompt. Writing the hook's own test also found a real shellcheck warning (SC1007) in the test file: the hook catches its author too. Note: SC2086 is info level and does not fail run-local-tests (-S warning); use SC2168 for a fixture that must warn.
Check: `git config core.hooksPath` prints `.githooks` in a worker clone.
