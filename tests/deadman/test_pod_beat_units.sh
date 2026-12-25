#!/bin/bash
# Pod beat unit drafts (#2819): verify, apart from checker, how-to points at them.
cd "$(dirname "$0")/../.." || exit 1
D=modules/deadman
S=$D/pod-beat.service.draft
T=$D/pod-beat.timer.draft
H=wiki/howto/set-up-watch-group.md
fail=0
bad() { echo "FAIL: $*"; fail=1; }
grep -q 'deadman-check' "$S" "$T" && bad "beat unit names deadman-check"
grep -q '^Type=oneshot' "$S" || bad "service not oneshot"
grep -q '^TimeoutStartSec=' "$S" || bad "no TimeoutStartSec"
grep -q '^EnvironmentFile=' "$S" || bad "no EnvironmentFile"
grep -q '^OnUnitActiveSec=5min' "$T" || bad "timer not 5 min"
grep -q 'ExecStart=.*pod-beat' "$S" || bad "ExecStart not pod-beat"
# github-beat (#2837): after pod-beat, failure-tolerant ('-').
grep -q '^ExecStopPost=-.*github-beat' "$S" || bad "no failure-tolerant ExecStopPost github-beat"
grep -q '^ExecStartPost=' "$S" && bad "ExecStartPost skips github-beat when a peer fails"
grep -q '^ExecStart=.*github-beat' "$S" && bad "github-beat is ExecStart, could block the beat"
for f in pod-beat.service.draft pod-beat.timer.draft; do
  grep -q "$D/$f" "$H" || bad "how-to does not name $f"
  grep -q "$f" $D/README.md || bad "README does not name $f"
done
for v in POD_SELF POD_PEERS POD_SSH; do
  grep -q "$v" "$S" || bad "service comment lacks $v"
  grep -q "$v" "$H" || bad "how-to lacks $v"
done
if command -v systemd-analyze >/dev/null; then
  W=$(mktemp -d)
  trap 'rm -rf "$W"' EXIT
  cp "$S" "$W/pod-beat.service"; cp "$T" "$W/pod-beat.timer"
  out=$(XDG_RUNTIME_DIR=$W systemd-analyze --user verify "$W/pod-beat.service" "$W/pod-beat.timer" 2>&1)
  echo "$out" | grep -v 'No such file\|not executable' | grep -q . \
    && bad "verify: $out"
  rm -rf "$W"
else
  echo "SKIP: systemd-analyze missing"
fi
[ $fail = 0 ] && echo OK
exit $fail
