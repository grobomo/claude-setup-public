#!/bin/bash
# copy-push-signing-key (#3570): key reaches the fake ssh only on stdin;
# the remote file ends 0600; a symlink source is refused with no ssh call.
cd "$(dirname "$0")/../.." || exit 1
S=$PWD/modules/deadman/copy-push-signing-key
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
M=PRIVATEKEYBODY42
K='PRIVATE KEY'  # split so the leak scan sees no key header
printf -- '-----BEGIN %s-----\n%s\n-----END %s-----\n' "$K" "$M" "$K" >"$W/vapid-private.pem"
ln -s "$W/vapid-private.pem" "$W/link.pem"
run() { env W="$W" PATH="$W/bin:$PATH" HOME="$W/home" "$@"; }
out=$(run "$S" vps "$W/vapid-private.pem" 2>&1) || bad "run: $out"
grep -qF "$M" <<<"$out" && bad "key in output"
grep -qF "$M" "$W/argv" && bad "key in argv"
grep -qF "$M" "$W/stdin" || bad "key not on stdin"
F=$W/remote/.config/claude-vps/vapid-private.pem
cmp -s "$F" "$W/vapid-private.pem" || bad "remote content"
[ "$(stat -c %a "$F")" = 600 ] || bad "file mode $(stat -c %a "$F")"
run DEADMAN_HOST=envhost "$S" "" "$W/vapid-private.pem" >/dev/null 2>&1
grep -q envhost "$W/argv" || bad "DEADMAN_HOST not used"
n=$(wc -l <"$W/calls")
run "$S" vps "$W/link.pem" >/dev/null 2>&1
[ $? = 1 ] || bad "symlink not exit 1"
run "$S" vps "$W/missing.pem" >/dev/null 2>&1
[ $? = 1 ] || bad "missing not exit 1"
run env -u DEADMAN_HOST "$S" "" "$W/vapid-private.pem" >/dev/null 2>&1
[ $? = 2 ] || bad "no target not exit 2"
[ "$(wc -l <"$W/calls")" = "$n" ] || bad "bad input called ssh"
[ $fail = 0 ] && echo "ok: copy-push-signing-key"
exit $fail
