# Lesson: a "root dir" path rule must list the user files inside it, including the scripts a user unit runs (#905)

deploy-main marks every file under `modules/claude/sudo-window/` as root-installed and asks for a gsu plan. That dir also holds user-level parts: `install-sudo-audit-github-record.sh` refuses root ("Run as your normal user") and writes a systemd user path unit that runs `post-sudo-audits-to-github.sh` and `retire-ran-sudo-plans.sh` straight from the checkout. A merge touching them (#897) produced a false "not applied: root installs these" note. #541 had already added the gsu watcher to the allow-list (NOROOT_RE); the audit record was missed because only the installer was looked at, not what its unit runs.

Fix: add the installer and both scripts to NOROOT_RE, with a test that a root file in the same commit still gets the card. An explicit list beats grepping each file for a "not root" guard: it is reviewable in one line, and a helper script with no guard of its own (run by a user unit) would be missed by the grep.

Check: for a new file in a ROOT_RE dir, ask "who runs it?": grep the installers for its name (`grep -rn NAME modules`). If only a user unit or the user runs it, add it to NOROOT_RE and to the test.
