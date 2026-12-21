#!/bin/sh
# #1756: a card in Now with no route, no open PR, no blocked label goes
# back to Queued after ROUTE_STUCK_S; with a route, PR, label or inside
# the grace time it stays.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
R=$D/tools/route-cards-to-workers
cat >"$T/act" <<EOS
#!/bin/sh
echo "\$*" >>$T/acts
EOS
cat >"$T/prs" <<EOS
#!/bin/sh
cat $T/prs.json
EOS
chmod +x "$T/act" "$T/prs"
tick() { # STUCK_S LABELS
  S=$T/st; mkdir -p "$S"; : >"$T/acts"
  echo "[{\"number\":7,\"status\":\"Now\",\"prio\":1,\"state\":\"OPEN\",\"agent\":\"claude5\",\"labels\":[$2]}]" >"$T/cards.json"
  env STATE_DIR="$S" ROUTE_DB="$S/routes.db" ROUTE_HEARTBEAT="$S/hb.json" \
    ROUTE_WORKER_TICKS="$S/k.jsonl" ROUTE_REMOTE=0 ROUTE_WORKERS="w1" \
    ROUTE_CARDS_CMD="cat $T/cards.json" XDG_STATE_HOME="$T" \
    ROUTE_ACT_CMD="$T/act" ROUTE_PRS_CMD="$T/prs" ROUTE_STUCK_S="$1" \
    python3 -I "$R" >"$T/o" 2>&1
}
echo '[]' >"$T/prs.json"
tick 900 '"worker-ok"'
grep -q "^move 7 Queued" "$T/acts" && no "moved inside grace" || ok "grace: stays"
rm -f "$T/now-stuck.json"
tick 0 '"worker-ok"'
grep -q "^move 7 Queued" "$T/acts" && ok "stuck: moved to Queued" || no "no move: $(cat "$T/o")"
grep -q "^release 7 claude5" "$T/acts" && ok "status line released" || no "no release"
echo '[{"number":70,"state":"OPEN"}]' >"$T/prs.json"
tick 0 '"worker-ok"'
grep -q "^move 7" "$T/acts" && no "moved with open PR" || ok "open PR: stays"
echo '[]' >"$T/prs.json"
tick 0 '"worker-ok","blocked"'
grep -q "^move 7" "$T/acts" && no "moved blocked card" || ok "blocked: stays"
tick 0 '"manager"'
grep -q "^move 7" "$T/acts" && no "moved manager card" || ok "manager: stays"
exit $fail
