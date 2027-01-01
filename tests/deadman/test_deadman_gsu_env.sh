#!/bin/bash
# #3791: the deadman steps run like gsu runs them (env -i, no DEADMAN_*):
# shellcheck disable=SC2016,SC2015  # eval strings use the vars
# write-deadman-config makes the private file; the three scripts read it
# and reach a fake ssh; the key path is the key, not the host; no key as
# the app user: non-zero, no ssh call. Fake runuser/getent/ssh in PATH.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)/modules/deadman
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mkdir -p "$T/bin" "$T/home/app/.local/state/claude-setup"
printf '#!/bin/sh\necho "$@" >> "%s/ssh.args"; cat > "%s/ssh.in"\n' "$T" "$T" > "$T/bin/ssh"
printf '#!/bin/sh\nshift 3; exec "$@"\n' > "$T/bin/runuser"
printf '#!/bin/sh\necho "app:x:1:1::%s/home/app:/bin/sh"\n' "$T" > "$T/bin/getent"
printf '#!/bin/sh\necho 1000\n' > "$T/bin/id"
chmod +x "$T/bin/"*
printf 'USER=boss\nPLANUSER=app\n' > "$T/sudo.conf"
# gsu step shape: env -i with only these (plus test-only paths)
step() { env -i PATH="$T/bin:/usr/bin:/bin" HOME=/root LANG=C.UTF-8 \
  DEADMAN_CONF="$T/dm.conf" CLAUDE_SUDO_CONF="$T/sudo.conf" "$@"; }
printf 'VPS_TARGET=ops@vps.example.invalid\nVPS_REPO=/srv/repo\n' > "$T/inv"
step DEADMAN_INVENTORY="$T/inv" "$D/write-deadman-config" </dev/null >/dev/null
ok "config file mode 600" '[ "$(stat -c %a "$T/dm.conf")" = 600 ]'
ok "config holds host and repo" 'grep -qx "DEADMAN_HOST=ops@vps.example.invalid" "$T/dm.conf" && grep -qx "DEADMAN_VPS_REPO=/srv/repo" "$T/dm.conf"'
printf 'VPS_TARGET=x\nVPS_REPO=/srv/repo\n' > "$T/inv2"
step DEADMAN_INVENTORY="$T/inv2" "$D/write-deadman-config" </dev/null >/dev/null 2>&1
ok "bad target refused (rc 2)" '[ $? = 2 ]'
step DEADMAN_INVENTORY="$T/none" "$D/write-deadman-config" </dev/null >/dev/null 2>&1
ok "no inventory refused (rc 2), no prompt" '[ $? = 2 ]'
ssh-keygen -q -t ed25519 -N '' -f "$T/hk" 2>/dev/null; cp "$T/hk.pub" "$T/ping.pub"
step DEADMAN_PING_PUB="$T/ping.pub" "$D/install-deadman-ping-key" >/dev/null 2>&1; rc=$?
ok "ping-key step reaches ssh with the file host (rc $rc)" 'grep -q "ops@vps.example.invalid" "$T/ssh.args" && grep -q "/srv/repo/modules/deadman/deadman-record" "$T/ssh.in"'
: > "$T/ssh.args"
echo tok_abc | step "$D/write-deadman-github-token" >/dev/null 2>&1
ok "token step reaches ssh with the file host" 'grep -q "ops@vps.example.invalid" "$T/ssh.args"'
: > "$T/ssh.args"; rm -f "$T/ssh.in"
step "$D/copy-push-signing-key" >"$T/o" 2>&1; rc=$?
ok "key absent: rc 1 (rc $rc)" '[ $rc = 1 ]'
ok "key absent: no ssh call, clear message" '[ ! -s "$T/ssh.args" ] && grep -q "no signing key" "$T/o"'
echo FAKEKEY > "$T/home/app/.local/state/claude-setup/vapid-private.pem"
step "$D/copy-push-signing-key" >/dev/null 2>&1; rc=$?
ok "key present: ssh reached, key on stdin (rc $rc)" '[ $rc = 0 ] && grep -q FAKEKEY "$T/ssh.in"'
ok "host arg is the target, not a key path" 'grep -q "ops@vps.example.invalid" "$T/ssh.args" && ! grep -q "\.pem " "$T/ssh.args"'
ln -sf /etc/passwd "$T/k"; : > "$T/ssh.args"
step "$D/copy-push-signing-key" ops@h.example.invalid "$T/k" >/dev/null 2>&1
ok "explicit symlink key refused, no ssh" '[ $? = 1 ] && [ ! -s "$T/ssh.args" ]'
[ "$fails" = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
