#!/bin/bash
# Group beat unit drafts (#2819): verify, apart from checker, how-to points at them.
cd "$(dirname "$0")/../.." || exit 1
D=modules/deadman
S=$D/group-beat.service.draft
T=$D/group-beat.timer.draft
H=wiki/howto/set-up-watch-group.md
fail=0
bad() { echo "FAIL: $*"; fail=1; }
grep -q 'deadman-check' "$S" "$T" && bad "beat unit names deadman-check"
grep -q '^Type=oneshot' "$S" || bad "service not oneshot"
grep -q '^TimeoutStartSec=' "$S" || bad "no TimeoutStartSec"
grep -q '^EnvironmentFile=' "$S" || bad "no EnvironmentFile"
grep -q '^OnUnitActiveSec=5min' "$T" || bad "timer not 5 min"
grep -q 'ExecStart=.*group-beat' "$S" || bad "ExecStart not group-beat"
# github-beat (#2837): after group-beat, failure-tolerant ('-').
grep -q '^ExecStopPost=-.*github-beat' "$S" || bad "no failure-tolerant ExecStopPost github-beat"
grep -q '^ExecStartPost=' "$S" && bad "ExecStartPost skips github-beat when a peer fails"
grep -q '^ExecStart=.*github-beat' "$S" && bad "github-beat is ExecStart, could block the beat"
for f in group-beat.service.draft group-beat.timer.draft; do
  grep -qE "$D/($f|${f/group/pod})" "$H" || bad "how-to does not name $f"
  grep -q "$f" $D/README.md || bad "README does not name $f"
done
for v in GROUP_SELF GROUP_PEERS GROUP_SSH; do
  grep -q "$v" "$S" || bad "service comment lacks $v"
  grep -qE "$v|${v/GROUP/POD}" "$H" || bad "how-to lacks $v"
done
if command -v systemd-analyze >/dev/null; then
  W=$(mktemp -d)
  trap 'rm -rf "$W"' EXIT
  cp "$S" "$W/group-beat.service"; cp "$T" "$W/group-beat.timer"
  out=$(XDG_RUNTIME_DIR=$W systemd-analyze --user verify "$W/group-beat.service" "$W/group-beat.timer" 2>&1)
  echo "$out" | grep -v 'No such file\|not executable' | grep -q . \
    && bad "verify: $out"
  rm -rf "$W"
else
  echo "SKIP: systemd-analyze missing"
fi
[ $fail = 0 ] && echo OK
exit $fail
