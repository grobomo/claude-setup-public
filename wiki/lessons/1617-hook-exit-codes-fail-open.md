# Lesson: a Claude Code hook that crashes lets the call through unless the hook fails closed (#1617)
Topics: security

The hooks docs say a PreToolUse command hook blocks only on exit code 2 or a deny JSON; any other exit code (a Python traceback is 1) is a non-blocking error and the tool call proceeds, and so does a timeout. A security hook written the usual way fails open on its own bug. Fix: catch every exception and print the deny JSON, and set `"onFailure": "block"` (v2.1.295+) for crashes and timeouts. Also: managed hooks need a managed (root-owned) script, or the user edits the script instead of the setting.
Check: `tests/test_firewall_hook.sh` case 15 (garbage input is denied) and case 17 (template has onFailure block).
