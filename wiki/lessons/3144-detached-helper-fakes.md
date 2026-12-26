# Lesson: start a slow job through one helper with env-named fakes, so its systemd-run argv is testable without systemd (#3144)
Topics: clock systemd

A helper that ends in `exec systemd-run ...` is easy to test if the binary names come from env vars (SYSTEMD_RUN, SYSTEMCTL): a fake logs its argv and the test greps it. Keep one real run (MAXSEC 1 on sleep 10) that proves the ExecStopPost failure line, and print SKIP when `systemctl --user` is missing.

Gotcha: systemd reads `$VAR` in a unit command line itself, so write `$$` for each shell `$` inside ExecStopPost. Part of #1728.
