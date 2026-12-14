# Lesson: journalctl -o json hides the "no access" hint, so a script cannot see it lost access (#369)

The SSH-login alert ran `journalctl -u sshd -o json` as an account that had lost read access to the system journal. journalctl printed nothing and exited 0, the same as "no logins", so the alert went silent for days. Checked on this server (systemd 257): with the default or `-o short-iso` output, journalctl prints "Hint: You are currently not seeing messages from other users and the system." on stderr; with `-o json` it prints nothing at all. Exit code is 0 either way.

Fix pattern: probe access in a text output mode (`journalctl -u UNIT -n 0 --no-pager`, read stderr), and cross-check with an independent source of the same events (here wtmp via `last`). A first test that disabled the probe still passed, because the cross-check caught the same case; the test had to assert which check fired.

Check: run the job's exact journalctl command as the job's account, plus the same command without `-o json`, and compare. "Empty and exit 0" is not proof of "nothing happened".
