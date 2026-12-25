# Lesson: ship unit drafts as files and test them with systemd-analyze verify (#2819)
Topics: deploy-and-services shell-and-scripts

Unit text pasted in a how-to drifts and is never checked. Keep it as `.draft` files and test them: copy them to a temp dir under their real names and run `XDG_RUNTIME_DIR=$D systemd-analyze --user verify` (a bare `--user verify` is blocked: it replaces the user manager's socket). Filter "No such file" lines, since the install paths do not exist in the test. Skip with a line when the tool is missing.
