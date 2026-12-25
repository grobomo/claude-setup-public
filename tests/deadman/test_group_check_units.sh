#!/bin/bash
# Group check-loop unit drafts (#2832): check then beat.
cd "$(dirname "$0")/../.." || exit 1
D=modules/deadman
S=$D/group-check.service.draft
T=$D/group-check.timer.draft
fail=0
bad() { echo "FAIL: $*"; fail=1; }
head -1 "$S" | grep -q '^# Draft: not installed, copy to ~/.config/systemd/user/' || bad "service header"
head -1 "$T" | grep -q '^# Draft: not installed, copy to ~/.config/systemd/user/' || bad "timer header"
grep -q '^Type=oneshot' "$S" || bad "service not oneshot"
grep -q '^OnUnitActiveSec=5min' "$T" || bad "timer not 5 min"
c=$(grep -n '^ExecStart=.*deadman-check' "$S" | head -1 | cut -d: -f1)
b=$(grep -n '^ExecStart=.*group-beat' "$S" | head -1 | cut -d: -f1)
[ -n "$c" ] && [ -n "$b" ] && [ "$c" -lt "$b" ] || bad "check must come before beat"
for p in $(grep -o '^ExecStart=-\?/usr/bin/python3 -I [a-z-]*' "$S" | awk '{print $NF}'); do
  [ -f "$D/$p" ] || bad "ExecStart file missing: $p"
done
grep -qiE 'vps|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|\.(com|net|org)\b' "$S" "$T" && bad "real host name or IP"
if command -v systemd-analyze >/dev/null; then
  W=$(mktemp -d)
  trap 'rm -rf "$W"' EXIT
  cp "$S" "$W/group-check.service"; cp "$T" "$W/group-check.timer"
  out=$(XDG_RUNTIME_DIR=$W systemd-analyze --user verify "$W/group-check.service" "$W/group-check.timer" 2>&1)
  echo "$out" | grep -v 'No such file\|not executable' | grep -q . \
    && bad "verify: $out"
else
  echo "SKIP: systemd-analyze missing"
fi
[ $fail = 0 ] && echo OK
exit $fail
