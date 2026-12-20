# Lesson: a hook that matches on shell_text cannot read quoted values, so read the raw command for them (#1597)
Topics: shell-and-scripts security

`shell_text()` (block-sudo-probes.py) blanks quoted strings so `echo "gh pr merge"` is not an action. The same blanking hides `--label "worker-ok"`. The hook finds the command (`board add`) in the blanked text, then reads the label from the raw command. A rule that needs a quoted value must do both, and the test needs a quoted case.

- A fail-closed hook: once an action matches, every error (bad flag file, unwritable log) denies; only unreadable hook input allows.
- Make a break-glass flag carry a maximum lifetime in the hook, not only an expiry in the file, so a far-future flag does not become a standing bypass.
