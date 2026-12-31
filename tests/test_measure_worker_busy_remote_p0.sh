#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4644: a remote worker-ctl run row names a card by its bare
# number ("4317"). It must count in p0busy like a local route-N.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
M=${MEASURE_TOOL:-$D/tools/measure-worker-busy}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
N=1800000000; B=$((N-36000))   # 10 h window
export MEASURE_NOW=$N ROUTE_ROSTER=$T/roster
export ROUTE_SSH=$T/fakessh XDG_STATE_HOME=$T/st
export STATE_DIR=$T/st/claude-setup
mkdir -p "$STATE_DIR"
echo '{"card":1}' >"$STATE_DIR/P0"
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S+0000; }
# local lc: route-2 (P0) for 1 h, as before
{
printf '%s\troute-2\tstart\tx\n' "$(iso $B)"
printf '%s\troute-2\tend\trc=0\n' "$(iso $((B+3600)))"
} >"$STATE_DIR/as-lc.log"
printf 'local lc 1\nh1.example r1 1\n' >"$T/roster"
# remote r1: bare 2 (P0) 1 h, bare 3 (not P0) 2 h
cat >"$T/fakessh" <<EOF
#!/bin/sh
echo '{"user":"r1","runs":[[$B,"2","start",null],[$((B+3600)),"2","end",0],[$((B+3600)),3,"start",null],[$((B+10800)),3,"end",0]]}'
EOF
chmod +x "$T/fakessh"
printf '#!/bin/sh\n[ "$1" = 2 ] && echo p0-of-1 || echo worker-ok\n' >"$T/labels"
chmod +x "$T/labels"
export MEASURE_LABELS_CMD=$T/labels
out=$(python3 -I "$M" --hours 10 2>&1)
echo "$out"
echo "$out" | grep -q '^r1  *30% p0  *10% ' \
  && ok "remote bare P0 id counts in p0busy" \
  || no "remote p0busy"
echo "$out" | grep -q '^r1 .* n=2' \
  && ok "remote runs still counted" || no "runs"
echo "$out" | grep -q '^lc  *10% p0  *10% ' \
  && ok "local route-N unchanged" || no "local"
# only non-P0 remote run: p0 stays 0
sed -i 's/"2"/"3"/g' "$T/fakessh"
out=$(python3 -I "$M" --hours 10 2>&1)
echo "$out" | grep -q '^r1  *30% p0  *0% ' \
  && ok "non-P0 remote run not in p0busy" \
  || no "non-P0: $out"
exit $fail
