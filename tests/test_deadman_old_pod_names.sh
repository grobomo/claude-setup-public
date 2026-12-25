#!/usr/bin/env bash
# #2850: the old pod names still work: each old path
# is a wrapper that maps POD_* env and runs the new one.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
D=$R/modules/deadman
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
printf '#!/bin/sh\necho call >>%s/ssh.log\ncat >/dev/null\n' "$T" >"$T/ssh"
chmod +x "$T/ssh"
printf 'n1 T 20\nn2 T 20\n' >"$T/peers"
# old pod-beat, old env names only
POD_PEERS=$T/peers POD_SELF=n1 POD_SSH=$T/ssh "$D/pod-beat" 2>"$T/err"; r=$?
[ $r = 0 ] && [ -s "$T/ssh.log" ] && ok "pod-beat beats" || no "pod-beat rc=$r"
# old check-pod-peers: sane file
POD_PEERS=$T/peers POD_SELF=n1 "$D/check-pod-peers" >"$T/out" 2>&1; r=$?
[ $r = 0 ] && grep -q 'peers: 2' "$T/out" && ok "check-pod-peers ok" || no "check-pod-peers rc=$r"
# old check-pod-peers: self missing is refused
POD_PEERS=$T/peers POD_SELF=n9 "$D/check-pod-peers" >/dev/null 2>&1; r=$?
[ $r = 1 ] && ok "check-pod-peers warns" || no "check-pod-peers warn rc=$r"
# old peers file path, no env: found by the wrapper
H=$T/h; mkdir -p "$H/.config/claude-setup"; cp "$T/peers" "$H/.config/claude-setup/pod-peers"
HOME=$H POD_SELF=n1 "$D/check-pod-peers" >"$T/out" 2>&1; r=$?
[ $r = 0 ] && ok "old pod-peers file used" || no "old file rc=$r"
# deadman-check reads an old POD_PEERS too
POD_PEERS=$T/peers DEADMAN_DIR=$T/d python3 -I "$D/deadman-check" --status >"$T/out" 2>&1
grep -q n2 "$T/out" && ok "deadman-check old env" || no "deadman-check old env: $(cat "$T/out")"
# #2869: old unit drafts run them as python3 -I PATH
rm -f "$T/ssh.log"
POD_PEERS=$T/peers POD_SELF=n1 POD_SSH=$T/ssh python3 -I "$D/pod-beat" 2>"$T/err"; r=$?
[ $r = 0 ] && [ -s "$T/ssh.log" ] && ok "python3 pod-beat" || no "python3 pod-beat rc=$r $(cat "$T/err")"
POD_PEERS=$T/peers POD_SELF=n1 python3 -I "$D/check-pod-peers" >"$T/out" 2>&1; r=$?
[ $r = 0 ] && grep -q 'peers: 2' "$T/out" && ok "python3 check-pod-peers" || no "python3 check-pod-peers rc=$r"
# #2869: a spaced POD_SSH reaches the beat as one value
rm -f "$T/ssh.log"
POD_PEERS=$T/peers POD_SELF=n1 POD_SSH="$T/ssh -o X=1" "$D/pod-beat" 2>"$T/err"; r=$?
[ $r = 0 ] && [ -s "$T/ssh.log" ] && ok "spaced POD_SSH" || no "spaced POD_SSH rc=$r $(cat "$T/err")"
exit $fail
