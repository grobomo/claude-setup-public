#!/bin/bash
# Test (#3714): the console-runner-prune clock job, with a fake CR_LIB.
cd "$(dirname "$0")/.." || exit 1
J=$PWD/modules/clock/jobs.d/console-runner-prune
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
mk() { # mk LIBDIR: fake lib with two profiles; the fake logs each call
  mkdir -p "$1/wiki/legal/consent-profiles"
  : > "$1/wiki/legal/consent-profiles/a.json"
  : > "$1/wiki/legal/consent-profiles/b.json"
  cat > "$1/start-console-session.sh" <<'F'
#!/bin/bash
echo "$*" >> "$CALLS"
[ -n "$FAIL_ON" ] && case "$*" in *"$FAIL_ON"*) exit 2 ;; esac
exit 0
F
  chmod +x "$1/start-console-session.sh"
}
export CALLS=$T/calls
mk "$T/lib"
export CR_LIB=$T/lib CLOCK_STATE_DIR=$T/state

out=$("$J" 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(wc -l < "$CALLS")" = 2 ] && grep -q "prune --profile $T/lib/wiki/legal/consent-profiles/a.json" "$CALLS" \
  && grep -q "b.json" "$CALLS" && ok "two profiles -> two prune calls" || bad "two profiles: rc=$rc calls=$(cat "$CALLS" 2>&1) out=$out"

"$J" >/dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(wc -l < "$CALLS")" = 2 ] && ok "same day again -> no call" || bad "second run called prune: rc=$rc"

: > "$CALLS"
out=$(CR_LIB=$T/none "$J" 2>&1); rc=$?
[ $rc -eq 0 ] && [ ! -s "$CALLS" ] && [ "$out" = "console-runner-prune: not installed" ] && ok "no CR_LIB -> exit 0, no call" || bad "no CR_LIB: rc=$rc out=$out"

rm -rf "$T/state"
out=$(FAIL_ON=b.json "$J" 2>&1); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q "b.json" && ! echo "$out" | grep -q "a.json" && ok "prune exit 2 -> job exits 1 naming the profile" || bad "failing prune: rc=$rc out=$out"
[ ! -e "$T/state/console-runner-prune.day" ] && ok "failed run leaves no stamp" || bad "stamp written after failure"
exit $fail
