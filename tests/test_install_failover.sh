#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # eval strings, call via ok
# Test modules/failover/install-failover.sh (#2147) in a ROOT prefix:
# user, sudoers drop-in, key line, refusals, re-run, --undo.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/failover/install-failover.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\nexit 0\n' > "$T/vs"; chmod +x "$T/vs"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/r; H=$R/var/lib/claude-fence; FS=/opt/claude-setup/modules/failover/fence-self
run() { ROOT=$R VISUDO=$T/vs sh "$I" "$@"; }
ok "no fence-self: refused" '! run >/dev/null 2>&1'
mkdir -p "$R${FS%/*}"; : > "$R$FS"
echo 'ssh-ed25519 AAAAC3Nza1 epoch-main' > "$T/k1"
echo 'ssh-ed25519 AAAAC3Nza2 other' > "$T/k2"
out=$(run 2>&1); rc=$?
ok "no key: exits 0 ($out)" '[ $rc = 0 ]'
ok "user made" 'grep -q "^useradd --system --user-group .* claude-fence$" "$R/accounts.log"'
ok "sudoers only fence-self" '[ "$(cat "$R/etc/sudoers.d/claude-fence")" = "claude-fence ALL=(root) NOPASSWD: $FS" ]'
ok "sudoers 0440" '[ "$(stat -c %a "$R/etc/sudoers.d/claude-fence")" = 440 ]'
ok "no key file yet" '[ ! -e "$H/.ssh/authorized_keys" ]'
run "$T/k1" >/dev/null 2>&1; rc=$?
ok "key run exits 0" '[ $rc = 0 ]'
ok "key line forced + restrict" '[ "$(cat "$H/.ssh/authorized_keys")" = "command=\"sudo -n $FS\",restrict ssh-ed25519 AAAAC3Nza1 epoch-main" ]'
ok "key file root-owned" 'grep -qx "chown -R root:root $H/.ssh" "$R/accounts.log"'
run "$T/k2" >/dev/null 2>&1
ok "re-run replaces key" '[ "$(wc -l < "$H/.ssh/authorized_keys")" = 1 ] && grep -q Nza2 "$H/.ssh/authorized_keys" && ! grep -q Nza1 "$H/.ssh/authorized_keys"'
echo 'command="id" ssh-ed25519 AAAA x' > "$T/bad1"
printf 'ssh-ed25519 AAAA a\nssh-ed25519 BBBB b\n' > "$T/bad2"
echo 'ssh-ed25519 AAAA x;id' > "$T/bad3"
ok "key with options refused" '! run "$T/bad1" >/dev/null 2>&1'
ok "two-line key file refused" '! run "$T/bad2" >/dev/null 2>&1'
ok "shell chars in key refused" '! run "$T/bad3" >/dev/null 2>&1'
ok "missing key file refused" '! run "$T/none" >/dev/null 2>&1'
ok "bad option refused" '! run --bogus >/dev/null 2>&1'
ok "not root, no ROOT: refused" '! sh "$I" >/dev/null 2>&1'
cat > "$T/vs-bad" <<'X'
#!/bin/sh
exit 1
X
chmod +x "$T/vs-bad"; rm -f "$R/etc/sudoers.d/claude-fence"
ok "failed visudo check: refused, nothing left" '! ROOT=$R VISUDO=$T/vs-bad sh "$I" >/dev/null 2>&1 && [ ! -e "$R/etc/sudoers.d/claude-fence" ] && [ ! -e "$R/etc/sudoers.d/claude-fence.tmp" ]'
V=$T/victim; echo keep > "$V"
rm -f "$H/.ssh/authorized_keys"; ln -s "$V" "$H/.ssh/authorized_keys"
ok "symlinked key file refused" '! run "$T/k1" >/dev/null 2>&1 && [ "$(cat "$V")" = keep ]'
rm -f "$H/.ssh/authorized_keys"
run "$T/k1" >/dev/null 2>&1
run --undo >/dev/null 2>&1
ok "undo removes sudoers, key, home" '[ ! -e "$R/etc/sudoers.d/claude-fence" ] && [ ! -e "$H" ]'
ok "undo removes user" 'grep -qx "userdel -r claude-fence" "$R/accounts.log"'
ok "undo twice is fine" 'run --undo >/dev/null 2>&1'
if [ $fails = 0 ]; then echo "ok: install failover"; else echo "$fails FAIL"; exit 1; fi
