#!/bin/bash
# Test for run-all-scenarios (#1849): fake scenarios dir, fake runner.
cd "$(dirname "$0")/../.." || exit 1
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/good" "$T/s/bad" "$T/s/none"
echo 1 >"$T/s/bad/fail-me"; echo 1 >"$T/s/none/skip-me"
cat >"$T/runner" <<'R'
#!/bin/bash
# fake run-scenario: last arg is the name; [ -f fail-me ] fails, skip-me skips
n=${*: -1}
[ -f "$HARNESS_SCENARIOS_DIR/$n/fail-me" ] && { echo "boom $n"; exit 1; }
[ -f "$HARNESS_SCENARIOS_DIR/$n/skip-me" ] && exit 77
echo "args: $*" >>"$HARNESS_SCENARIOS_DIR/../args"
exit 0
R
chmod +x "$T/runner"
export HARNESS_SCENARIOS_DIR=$T/s HARNESS_RUN_SCENARIO=$T/runner
bad=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2', want '$3')"; bad=1; fi; }
out=$(tests/harness/run-all-scenarios 2>/dev/null); rc=$?
ck "exit 1 when one is red" "$rc" 1
ck "bad line" "$(grep -c '^FAIL bad [0-9]*s$' <<<"$out")" 1
ck "good line" "$(grep -c '^PASS good [0-9]*s$' <<<"$out")" 1
ck "skip line" "$(grep -c '^SKIP none [0-9]*s$' <<<"$out")" 1
ck "count line" "$(tail -n 1 <<<"$out")" "3 scenarios: 1 pass, 1 fail, 1 skip"
ck "stdout is one line per scenario plus count" "$(wc -l <<<"$out")" 4
err=$(tests/harness/run-all-scenarios 2>&1 >/dev/null)
ck "red output shown on stderr" "$(grep -c 'boom bad' <<<"$err")" 1
out=$(tests/harness/run-all-scenarios --only 'g*' 2>&1); rc=$?
ck "--only green exits 0" "$rc" 0
ck "--only count" "$(tail -n 1 <<<"$out")" "1 scenarios: 1 pass, 0 fail, 0 skip"
out=$(tests/harness/run-all-scenarios --only 'zzz*' 2>&1); rc=$?
ck "no match exits 1" "$rc" 1
rm -f "$T/args"; : 
tests/harness/run-all-scenarios --target hub --only 'g*' >/dev/null 2>&1
ck "options pass through" "$(cat "$T/args")" "args: --target hub good"
exit "$bad"
