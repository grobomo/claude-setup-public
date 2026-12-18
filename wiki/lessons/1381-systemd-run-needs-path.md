# Lesson: systemd-run units need an explicit PATH
Topics: workers deploy-and-services

`systemd-run --user CMD` starts CMD from the user manager, not the shell, so it does not get the login PATH (`~/.local/bin` and others). On 2026-12-18 a qa-notes run failed with `FileNotFoundError: 'gh'`.

- Pass `-E PATH="$PATH" -E HOME="$HOME"` and `--working-directory=DIR`.
- Check: `systemd-run --user --wait -P -E PATH="$PATH" sh -c 'command -v gh'` prints a path.
