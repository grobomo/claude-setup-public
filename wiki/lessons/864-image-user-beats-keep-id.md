# Lesson: with rootless podman, check `id` inside the container; the image's USER can beat --userns=keep-id (#864)

Symptom: `tools/check-comms-app-browser` failed in other accounts with "[Errno 13] Permission denied: '/out/NAME.png'", while CI passed on the same commit. CI runs the screenshots on the runner directly, not in the container, so it never hit this.

Cause (measured as claude2, uid 1002, podman 6.1.4): `podman run --rm --userns=keep-id localhost/claude-browser id` printed `uid=1000(browser)`. The image sets `USER browser` (uid 1000), and that user won over keep-id, so the process was not the host user. The bind-mounted /out (host owner 1002, mode 755) was then not writable: `touch /out/a.png` gave "Permission denied". The host account with uid 1000 happens to match the image's user, so the bug only shows up in some accounts. podman-run(1) says keep-id "overrides the image's USER instruction unless you explicitly set --user"; the measurement says otherwise here, so trust `id`, not the man page.

Fix: pass `--user "$(id -u):$(id -g)"` together with `--userns=keep-id`. Then `id` prints the host uid and `touch /out/a.png` makes a file owned by the host user.

**Lesson:** a bind mount works only if the uid inside the container maps to the host owner of the directory. Before you blame SELinux (:Z) or the files, run `id` in the container with the same flags and compare it with `id -u` on the host. Never rely on keep-id alone when the image has a USER line: set `--user` explicitly.

Check: `tests/test_check_comms_app_browser.sh` case 1h (the run passes `--user UID:GID`).
