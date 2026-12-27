#!/bin/bash
# install-deadman-ping-key (#3563): fake ssh first on PATH records argv and
# stdin and runs the remote command in a temp home.
cd "$(dirname "$0")/../.." || exit 1
S=$PWD/modules/deadman/install-deadman-ping-key
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }
mkdir "$W/bin" "$W/home" "$W/remote"
cat >"$W/bin/ssh" <<'FAKE'
#!/bin/bash
echo "$*" >>"$W/argv"
echo x >>"$W/calls"
while [[ $1 == -* ]]; do [ "$1" = -o ] && shift; shift; done
shift
tee -a "$W/stdin" | HOME=$W/remote sh -c "$*"
FAKE
chmod +x "$W/bin/ssh"
BLOB=AAAAC3Nza1
echo "ssh-ed25519 $BLOB c" >"$W/ed.pub"
echo "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQ c" >"$W/rsa.pub"
run() { env W="$W" PATH="$W/bin:$PATH" HOME="$W/home" "$@"; }
A=$W/remote/.ssh/authorized_keys
run DEADMAN_VPS_REPO=/opt/r DEADMAN_PING_PUB="$W/ed.pub" "$S" vps >/dev/null 2>&1 || bad "arg run"
grep -q 'vps' "$W/argv" || bad "target not in argv"
[ "$(wc -l <"$A")" = 1 ] || bad "not one line"
want="command=\"/opt/r/modules/deadman/deadman-record\",restrict ssh-ed25519 $BLOB"
grep -qF "$want" "$A" || bad "line wrong: $(cat "$A")"
[ "$(stat -c %a "$W/remote/.ssh")" = 700 ] || bad "ssh dir mode"
[ "$(stat -c %a "$A")" = 600 ] || bad "file mode"
run DEADMAN_HOST=envhost DEADMAN_VPS_REPO=/opt/r DEADMAN_PING_PUB="$W/ed.pub" "$S" >/dev/null 2>&1 || bad "env run"
grep -q envhost "$W/argv" || bad "DEADMAN_HOST not used"
[ "$(wc -l <"$A")" = 1 ] || bad "second run added a copy"
n=$(wc -l <"$W/calls")
run DEADMAN_VPS_REPO=/opt/r DEADMAN_PING_PUB="$W/rsa.pub" "$S" vps >/dev/null 2>&1
[ $? = 2 ] || bad "rsa not exit 2"
[ "$(wc -l <"$W/calls")" = "$n" ] || bad "rsa called ssh"
for c in "DEADMAN_VPS_REPO=/opt/r" "DEADMAN_HOST=h"; do
  # shellcheck disable=SC2086
  e=$(run env -u DEADMAN_HOST -u DEADMAN_VPS_REPO $c DEADMAN_PING_PUB="$W/ed.pub" "$S" 2>&1 >/dev/null)
  rc=$?
  [ $rc = 2 ] || bad "missing input exit $rc ($c)"
  [ "$(wc -l <<<"$e")" = 1 ] || bad "not one stderr line ($c)"
done
[ "$(wc -l <"$W/calls")" = "$n" ] || bad "bad input called ssh"
[ $fail = 0 ] && echo "ok: install-deadman-ping-key"
exit $fail
