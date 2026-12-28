# Lesson: sudo with !pam_session sets no XDG_RUNTIME_DIR, so every worker-side `systemctl --user` needs its own fallback (pain c-924)
Topics: workers systemd security
<!-- Index: Lesson: !pam_session means no XDG_RUNTIME_DIR (pain c-924) -->

- What: the #3383 sudoers line `Defaults>claude2,... !pam_session` (installed by the 2728 steps, 2026-12-27 05:26) keeps worker runs in the runner cgroup. It also stopped pam_systemd from running, so worker runs lost XDG_RUNTIME_DIR. From then on, tools/heal-user-manager failed its probe on every worker start ("$XDG_RUNTIME_DIR not defined") while every user manager was healthy: 96 false pain signals in 16 h.
- Fix: the healer falls back to /run/user/UID when it exists, like install-worker-user-units.sh already did.
- How it showed: the journal had no `Started session-cNNNN` lines after 05:27 (204 the evening before) and no `pam_unix(sudo:session)` lines.
- **Gotcha:** only claude2 has a hub token, so claude3/claude4 failed the same way without a sound (pain-raise `|| true`). If one worker signals, check whether the others can signal at all.
- Pattern: when a sudo or PAM change lands, grep the worker-side scripts for `--user` calls and check that each one sets XDG_RUNTIME_DIR itself.
