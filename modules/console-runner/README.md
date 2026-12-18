# console-runner

Audited runner for a provider console (plan phase 2.3, decision
0109). Tested only against a fake console, no real provider.

First steps: `bash tests/test_console_runner.sh`.

- `console_runner.py`: the safety core. Target lock, URL lock,
  deny list, approved-element check, hash-chained action log with
  masked screenshots, stop, credential time box.
- `fake_console.py`: fake provider with a target and two decoys.

Not built yet: the real browser driver (Playwright, no trace), the
runner user and the log-host sender (a sink function today), the
container. Each is a later card.
