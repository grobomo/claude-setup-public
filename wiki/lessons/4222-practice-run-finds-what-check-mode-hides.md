# Lesson: a how-to that runs a playbook is only proven by a real practice run, because `--check` stops on tasks that a real run passes (#4222)
Topics: testing wiki-and-docs

Part 5 of the new-VPS guide tells Claude to run the playbook with `--check --diff` first. In a practice run in an AlmaLinux 10 systemd container (`wiki/reports/quickstart-step10-practice-run.md`) the dry run stopped six times on tasks that depend on an earlier task that `--check` skips (the repo file, the timer, the plugin install), and the same host passed the real run. The guide also told a customer to use `root` in one place and "not root" in another; only running the boxes in order showed it. A container run also hides the opposite: auditd, SELinux, logind and reboot do not exist there, so each such stop needs the real-VPS pass to be told apart (the report marks them).

Check: run every box of the guide in order on a throwaway host, keep each output, mark each stop as container-only or not, and diff accounts, units, packages and /etc before and after (see also lesson 3585).
