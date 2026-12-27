#!/bin/bash
# Offline test for #3423: an empty split with idle P0 workers starts
# the planner run at once; a second one inside 30 min, or no idle
# worker, does not. S= overrides the router (run-mutation).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else
  echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/state"
printf '#!/bin/bash\necho "$*" >>"%s/plan.log"\n' "$T" >"$T/bin/plan"
printf '#!/bin/bash\necho "$*" >>"%s/sec.log"\n' "$T" >"$T/bin/sec"
chmod +x "$T"/bin/*
export STATE_DIR=$T/state ROUTE_PLANNER_RUN_CMD=$T/bin/plan
export ROUTE_SECRETARY_CMD=$T/bin/sec
split() {
  OUT=$(python3 -I - "$S" <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, sys, types
l = m.SourceFileLoader("rc", sys.argv[1])
rc = u.module_from_spec(u.spec_from_loader("rc", l)); l.exec_module(rc)
print("ret", rc.Router.split_empty(types.SimpleNamespace(
    dry=False, p0_open=lambda t: False,
    split_kick=lambda *a: rc.Router.split_kick(None, *a)),
    9, "claude2"))
PY
)
  PL=$(cat "$T/plan.log" 2>/dev/null); SL=$(cat "$T/sec.log" 2>/dev/null); }
echo '{"claude2": 1, "claude3": 1}' >"$T/state/p0-standby-seen.json"
split
chk "K1 one planner call" '[[ $(wc -l <"$T/plan.log") == 1 ]]'
chk "K2 says planner kicked" '[[ $OUT == *"planner kicked"* ]]'
chk "K3 no add-local item" '[[ -z $SL ]]'
chk "K4 journal line" 'grep -q "planner kicked" "$T/state/claude-work.log"'
split
chk "K5 second: still one planner call" '[[ $(wc -l <"$T/plan.log") == 1 ]]'
chk "K6 second: one p0 add-local" '[[ $(grep -c "^add-local p0 " <<<"$SL") == 1 ]]'
rm -f "$T"/*.log "$T/state/split-planner-kick.json"
echo '{}' >"$T/state/p0-standby-seen.json"
split
chk "K7 no idle: no planner call" '[[ -z $PL ]]'
chk "K8 no idle: no add-local" '[[ -z $SL ]]'
echo '{"claude3": 1}' >"$T/state/p0-standby-seen.json"
printf '#!/bin/bash\nexit 4\n' >"$T/bin/plan"
split
chk "K9 failed kick: p0 item instead" '[[ $SL == "add-local p0 "* ]]'
echo "passed $P failed $F"
[ "$F" = 0 ]
