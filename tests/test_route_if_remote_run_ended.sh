#!/bin/bash
# Offline tests for #1488: tools/route-if-remote-run-ended. Fake ssh
# (ROUTE_SSH) answers worker-ctl "runs"; fake router (ROUTE_CMD)
# logs each pass. R=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-"$D/tools/route-if-remote-run-ended"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export XDG_STATE_HOME=$T/state ROUTE_ENABLED=1 ROUTE_REMOTE=1
export ROUTE_ROSTER=$T/roster ROUTE_RE_TMO=2
printf 'local claude2 1\nvps2 claude5 1\n' >"$T/roster"
printf '#!/bin/bash\necho pass >>%s/passes\n' "$T" >"$T/rtr"
# fake ssh: logs a call, then acts by $T/mode
cat >"$T/ssh" <<EOS
#!/bin/bash
echo call >>$T/calls
case \$(cat $T/mode) in
 hang) exec sleep 30;;
 none) echo '{"user":"claude5","runs":[[1,5,"start",0]]}';;
 fresh) echo "{\"user\":\"claude5\",\"runs\":[[\$(cat $T/end),5,\"end\",0]]}";;
esac
EOS
date +%s >"$T/end"
chmod +x "$T/rtr" "$T/ssh"; export ROUTE_CMD=$T/rtr ROUTE_SSH=$T/ssh
n() { cat "$T/$1" 2>/dev/null | wc -l; }
S=$XDG_STATE_HOME/claude-setup/route-remote-now.json

echo none >"$T/mode"; OUT=$("$R" 2>&1)
chk "T1 no end marker: no route call" '[ "$(n passes)" = 0 ] && [ "$(n calls)" = 1 ]'

echo fresh >"$T/mode"; OUT=$("$R" 2>&1)
chk "T2 within 60s of the last call: no ssh" '[ "$(n calls)" = 1 ]'

python3 -c 'import json,sys;s=json.load(open(sys.argv[1]));s["vps2"]["last"]=0;json.dump(s,open(sys.argv[1],"w"))' "$S"
OUT=$("$R" 2>&1)
chk "T3 fresh marker: one route call" '[ "$(n passes)" = 1 ] && grep -q "calls last hour: 2" <<<"$OUT"'

python3 -c 'import json,sys;s=json.load(open(sys.argv[1]));s["vps2"]["last"]=0;json.dump(s,open(sys.argv[1],"w"))' "$S"
OUT=$("$R" 2>&1)
chk "T4 same marker again: no second route call" '[ "$(n passes)" = 1 ]'

rm -f "$S"; : >"$T/calls"; echo hang >"$T/mode"

# shellcheck disable=SC2034
t0=$(date +%s); OUT=$("$R" 2>&1)
# shellcheck disable=SC2034
t1=$(date +%s)
chk "T5 hanging ssh: cut after the timeout, no route call" '[ $((t1-t0)) -le 6 ] && [ "$(n calls)" = 1 ] && [ "$(n passes)" = 1 ]'
python3 -c 'import json,sys;s=json.load(open(sys.argv[1]));s["vps2"]["last"]=0;json.dump(s,open(sys.argv[1],"w"))' "$S"
OUT=$("$R" 2>&1)
chk "T6 failed host: not called again within 5 min" '[ "$(n calls)" = 1 ] && grep -q skipped <<<"$OUT"'
python3 -c 'import json,sys;s=json.load(open(sys.argv[1]));s["vps2"]["last"]=0;s["vps2"]["skip_until"]=1;json.dump(s,open(sys.argv[1],"w"))' "$S"
echo none >"$T/mode"; OUT=$("$R" 2>&1)
chk "T7 after the skip time: asked again" '[ "$(n calls)" = 2 ]'

OUT=$(ROUTE_ENABLED=0 "$R" 2>&1)
chk "T8 ROUTE_ENABLED off: nothing" '[ "$(n calls)" = 2 ]'
echo "passed $P, failed $F"
[ "$F" = 0 ]
