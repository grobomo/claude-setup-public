#!/bin/bash
# Test tools/measure-ci-per-merge with a fake gh (#1685).
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export FLOW_NOW=1800000000
ts() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
N=$FLOW_NOW
# 3 runs x 30 min = 90 min in window; 1 old run (ignored); 1 schedule run (ignored)
cat > "$T/runs.json" <<J
[{"event":"pull_request","createdAt":"$(ts $((N-3600)))","startedAt":"$(ts $((N-3600)))","updatedAt":"$(ts $((N-1800)))"},
 {"event":"pull_request","createdAt":"$(ts $((N-7200)))","startedAt":"$(ts $((N-7200)))","updatedAt":"$(ts $((N-5400)))"},
 {"event":"push","createdAt":"$(ts $((N-9000)))","startedAt":"$(ts $((N-9000)))","updatedAt":"$(ts $((N-7200)))"},
 {"event":"schedule","createdAt":"$(ts $((N-3600)))","startedAt":"$(ts $((N-3600)))","updatedAt":"$(ts $((N-600)))"},
 {"event":"pull_request","createdAt":"$(ts $((N-999999)))","startedAt":"$(ts $((N-999999)))","updatedAt":"$(ts $((N-990000)))"}]
J
{ echo -n '['; for i in 1 2 3 4 5 6; do echo -n "{\"mergedAt\":\"$(ts $((N-i*600)))\"},"; done
  echo "{\"mergedAt\":\"$(ts $((N-999999)))\"}]"; } > "$T/prs6.json"
echo '[]' > "$T/prs0.json"
cat > "$T/gh" <<'J'
#!/bin/bash
[ -n "${FAKE_FAIL:-}" ] && exit 1
case "$1" in run) cat "$FAKE_DIR/runs.json";; pr) cat "$FAKE_DIR/${FAKE_PRS}";; esac
J
chmod +x "$T/gh"
export FLOW_GH="$T/gh" FAKE_DIR="$T"
fail=0
check() { [ "$2" = "$3" ] || { echo "FAIL $1: got '$2' want '$3'"; fail=1; }; }
FAKE_PRS=prs6.json; export FAKE_PRS; check "90 min / 6 merges" "$(tools/measure-ci-per-merge 24)" 15
export FAKE_PRS=prs0.json; check "0 merges" "$(tools/measure-ci-per-merge 24)" null
export FAKE_PRS=prs6.json; FAKE_FAIL=1 tools/measure-ci-per-merge >"$T/o"; rc=$?
check "gh fail exit" "$rc" 0; check "gh fail out" "$(cat "$T/o")" null
[ $fail = 0 ] && echo "PASS test_measure_ci_per_merge"
exit $fail
