#!/bin/bash
# Test for tests/live/run-pain-scenarios-worker.sh (#1980): fake scenarios, fake runner.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/s/pain-0001-a" "$T/s/pain-0002-b" "$T/s/pain-0003-c" "$T/s/other"
echo 1 >"$T/s/pain-0002-b/fail-me"; echo 1 >"$T/s/pain-0003-c/skip-me"
cat >"$T/runner" <<'R'
#!/bin/bash
n=${*: -1}
[ -f "$HARNESS_SCENARIOS_DIR/$n/fail-me" ] && { echo "boom $n"; exit 1; }
[ -f "$HARNESS_SCENARIOS_DIR/$n/skip-me" ] && exit 77
exit 0
R
chmod +x "$T/runner"
export HARNESS_SCENARIOS_DIR=$T/s HARNESS_RUN_SCENARIO=$T/runner PAIN_SCENARIOS_WANT=3
bad=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2', want '$3')"; bad=1; fi; }
out=$(tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "exit 1 when red" "$rc" 1
ck "ok line" "$(grep -c '^ok pain-0001-a [0-9]*s$' <<<"$out")" 1
ck "FAIL line" "$(grep -c '^FAIL pain-0002-b ' <<<"$out")" 1
ck "skip counts as FAIL" "$(grep -c '^FAIL pain-0003-c ' <<<"$out")" 1
ck "non-pain dir ignored" "$(grep -c other <<<"$out")" 0
ck "total line" "$(grep '^[0-9]* scenarios' <<<"$out")" "3 scenarios: 1 ok, 2 FAIL"
rm -rf "$T/s/pain-0002-b" "$T/s/pain-0003-c"
out=$(PAIN_SCENARIOS_WANT=1 tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "all ok exits 0" "$rc" 0
out=$(tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "wrong count exits 1" "$rc" 1
out=$(PAIN_SCENARIOS_WANT=1 tests/live/run-pain-scenarios-worker.sh --wrong-owner no_such_kind 2>&1); rc=$?
ck "unknown kind exits 2" "$rc" 2
# #2037: default want = RCAs in the catalog
mk() { python3 -I -c 'import json,sys; json.dump({"rcas":{str(i):{} for i in range(int(sys.argv[1]))}},open(sys.argv[2],"w"))' "$1" "$2"; }
mkdir -p "$T/s/pain-0002-b" "$T/s/pain-0003-c"; rm -f "$T"/s/*/fail-me "$T"/s/*/skip-me
mk 3 "$T/c3.json"; mk 4 "$T/c4.json"
out=$(env -u PAIN_SCENARIOS_WANT PAIN_RCA_SIGNALS=$T/c3.json tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "3 RCAs, 3 dirs, no WANT: pass" "$rc" 0
out=$(env -u PAIN_SCENARIOS_WANT PAIN_RCA_SIGNALS=$T/c4.json tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "4 RCAs, 3 dirs: fails on count" "$rc" 1
out=$(env -u PAIN_SCENARIOS_WANT PAIN_RCA_SIGNALS=$T/none.json tests/live/run-pain-scenarios-worker.sh 2>&1); rc=$?
ck "unreadable catalog exits 2" "$rc" 2
exit "$bad"
