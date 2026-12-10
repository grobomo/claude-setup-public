# Review: gsu (claude-sudo-window) security audit (#106)

Date: 2026-12-09. Reviewer: Claude. Scope: claude-sudo-window.sh
(repo v8, installed v7), install-claude-sudo-window.sh,
shell/claude-sudo-window-commands.sh, post-sudo-audits-to-github.sh,
install-sudo-audit-github-record.sh. Read-only; no sudo used.

Threat model: Claude's user (or anything running as it) tries to make
root do more than the plan the user said "yes" to.

## Findings

### F1 (high): an approved step can run a file Claude changes later
Past plans ran `$ gsu-run sh ~CLAUDE_USER/.../setup-wireguard-server.sh`
after a `gsu-run sha256sum` of the same path. The "yes" pins the
command TEXT, not the file. The file is owned by Claude
(`ls -ld` 2026-12-09: claude:claude), so it can change between "yes"
and the step, or between the sha256sum step and the run. The hash
step only prints; it gates nothing.
Fix (plan step 1): new line `$ gsu-file NAME SHA256 PATH`. At grant,
before the plan is shown, root reads PATH as the user into the run
dir ($D/files/NAME, root-owned), checks SHA256, refuses the plan on a
mismatch, and shows the hash. Steps use `$GSU_FILES/NAME`. Rule for
Claude: never point a gsu-run step at a Claude-writable path.
Tests: hash mismatch -> refused; file changed after grant -> the
copy runs; break test: skip the hash check.

### F2 (low): predictable sibling temp file "$P.imp"
`important()` (line 72) writes "$P.imp" in /tmp as root. P is a
random mktemp name, and fs.protected_symlinks=1 and
fs.protected_regular=1 (read from /proc/sys/fs, 2026-12-09) block
symlink and pre-created-file tricks in sticky /tmp. Still fragile.
Fix (step 2): `W=$(mktemp -d)`, P=$W/plan, siblings inside $W,
`trap 'rm -rf "$W"' EXIT`.

### F3 (low): root steps inherit cwd and env from the user's sudo
run_one (line 122) runs `setsid sh -c "$3"` with the environment
sudo passed and the user's cwd. sudoers defaults could not be read
as Claude (permission denied); RHEL's default env_reset/secure_path
is from memory, NOT verified. Relative paths in a step resolve in
the user's cwd.
Fix (step 3): run steps with `cd /` and
`env -i PATH=/usr/sbin:/usr/bin HOME=/root LANG=C.UTF-8`.
Test: a step `pwd; env` logs "/" and only those vars.

### F4 (low): the GitHub record is posted from Claude-writable files
post-sudo-audits-to-github.sh reads ~/.local/state/claude-setup/
sudo-audits/TS.md, which Claude can edit before it is posted. The
root copy /var/log/claude-sudo-window/TS/audit.md is readable
(644, dir 750 root:claude) and cannot be edited by Claude.
Fix (step 4): post from the root copy; diff it with the user copy
and say so on the issue if they differ.

## Checked, OK
- Plan read as the user, ASCII-only, one copy shown = one copy run;
  used-plans hash (600) stops replays.
- STOP file: root only runs -e/-L tests on it.
- Log dirs root:claude 750, files root 644: read-only for Claude.
- sudoers rule via mktemp in /etc/sudoers.d, visudo -c, NOTAFTER;
  Claude's own user is refused `$ sudo` lines (decision 0030).
- The old limit "Claude can edit ~/.bashrc" is gone: the user's
  home is 700 and owned by the user since Claude got its own
  user (#8).
- Audit-posting scripts run as the user, no root, mktemp -d.

## Open
- Installed copy is v7; repo is v8. Fixes 1-3 change the root copy:
  needs a gsu install round (sudo plan, user "yes").
