# Lesson: a new test file does nothing in CI until a workflow line runs it (#885)

test_pin_browser_tar.sh (#715) was shellchecked by a glob, so it looked covered, but no workflow ran it. A broken pin script would have passed CI.

Rule: when you add `modules/*/tests/*.sh`, add a `run:` line for it in `.github/workflows/test-modules.yml` in the same PR. A shellcheck glob only lints; it never runs the test.

Check (prints every test no workflow mentions):

    for f in modules/*/tests/*.sh; do
      grep -q "$f" .github/workflows/*.yml || echo "$f"
    done

Caveat: a test run by a loop or glob (like `for t in modules/claude/usage/tests/*.sh`) is counted as missing by this check only if its path is not spelled out; the check has no false negatives for spelled-out paths. On 2026-12-16 it printed 13 files (listed in the PR for #885). Wiring them is separate work.
