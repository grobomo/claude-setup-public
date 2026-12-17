# Lesson: .shellcheckrc cannot set the severity, so one shared wrapper script is the only single place for -S warning (#1155)

- Context: CI shellcheck steps ran at the default severity (style), local checks at `-S warning` (#772, #773). Info findings passed locally and turned CI red.
- Tried: `severity=warning` in a `.shellcheckrc`. shellcheck 0.10.0 ignores it (an info finding still failed; tested in a temp dir). The rc file only takes keys like enable, disable, source-path, shell.
- Rule: run every CI shellcheck through `tools/shellcheck-ci`. A grep test refuses a bare `run: shellcheck` once the wrapper is in use.
- Check: `bash tests/test_ci_shellcheck_severity.sh`.
