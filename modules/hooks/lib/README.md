# hooks/lib: shared code for the hook dispatcher

<!-- Index: hooks/lib README || shared code of dispatch.py -->

A Python package imported by `modules/hooks/dispatch.py` (`from lib import policy`). No file here runs on its own. Background: #1758.

- `__init__.py`: empty; makes the folder a package so `from lib import ...` and the relative import in `policy.py` work.
- `policy.py`: the role policy, pure decision code. Reads a policy table (JSON, see `../policy.json`), finds the caller's role and returns allow, deny, context or count for a tool call. An unknown role gets a safe default kept in code, so a missing table never opens things up. Called by `dispatch.py` (the tests import it too).
- `splitter.py`: splits a shell command into segments. It loads `modules/claude/continuous-work/require-task-line.py` (and its helper `block-sudo-probes.py`) by path instead of copying it, so a fix there is a fix here. Used by `policy.py`.

## How to check it works

- `python3 -I tests/hooks/test_policy.py` (policy rules, safe default).
- `python3 -I tests/hooks/test_dispatch.py` (the dispatcher that imports this package).
- Both print their checks and exit 0 when all pass.
