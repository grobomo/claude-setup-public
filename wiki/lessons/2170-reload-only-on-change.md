# Lesson: an idempotent unit installer compares before it copies, so a re-run leaves files and systemd untouched (#2170)
Topics: deploy-and-services shell-and-scripts

A blind `cp` plus `daemon-reload` on every run still "works", but it changes mtimes and reloads systemd each time, so a test cannot tell a no-op re-run from a real change. modules/pain/install-pain-restarts-timer.sh runs `cmp -s` first, writes via a temp file and `mv` (never through a planted symlink), and reloads only when a unit changed; `enable --now` stays unconditional because it is idempotent itself (systemctl(1)).

Check: tests/test_install_pain_restarts_timer.sh, "second run copies nothing" and "second run no reload".
