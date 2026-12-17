#!/usr/bin/env bash
# Tests for modules/backup/log-network-traffic.sh (#1103).
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/backup/log-network-traffic.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export STATE_DIR=$T/st PROC_NET_DEV=$T/dev

# dev RX TX: fake counter file with lo (ignored) and eth0
dev() { printf 'Inter-|   Receive\n face |bytes packets errs drop fifo frame compressed multicast|bytes packets\n    lo: 999999999999 1 0 0 0 0 0 0 999999999999 1 0 0 0 0 0 0\n  eth0: %s 1 0 0 0 0 0 0 %s 1 0 0 0 0 0 0\n' "$1" "$2" > "$T/dev"; }
run() { NOW=$1 bash "$S" >"$T/out" 2>"$T/err"; }

dev 1000000000 500000000
run 2026-12-01; rc=$?
[ $rc = 0 ] && ok "first run exits 0" || no "first run rc $rc"
grep -q 'month_mb=0 ' "$T/out" && ok "first run counts nothing (lo ignored)" || no "first run: $(cat "$T/out")"
dev 51000000000 500000000
run 2026-12-02; rc=$?
[ $rc = 0 ] && grep -q 'in_mb=50000 .*month_mb=50000 quota_pct=10' "$T/out" && ok "delta counted, 10%" || no "delta: $rc $(cat "$T/out")"
[ "$(wc -l < "$STATE_DIR/traffic.log")" = 2 ] && ok "one log line per run" || no "log lines"
grep -q '10% of 500 GB' "$STATE_DIR/traffic-heartbeat" && ok "heartbeat line" || no "heartbeat"
[ ! -e "$STATE_DIR/traffic-alert" ] && ok "no alert file below 50%" || no "alert file early"

# crossing 250 GB (in + out) raises the alert
dev 251000000000 500000000
run 2026-12-03; rc=$?
[ $rc = 3 ] && grep -q '^ALERT' "$T/err" && [ -s "$STATE_DIR/traffic-alert" ] && ok "crossing 250 GB alerts (exit 3)" || no "alert: rc $rc $(cat "$T/err")"
grep -q '50% of the 500 GB' "$T/err" && ok "alert text names percent and quota" || no "alert text: $(cat "$T/err")"

# reboot: counters restart low; whole new value counted, still alerts
dev 1000000000 0
run 2026-12-04; rc=$?
[ $rc = 3 ] && grep -q 'month_mb=251000' "$STATE_DIR/traffic.log" && ok "reboot: new counter added" || no "reboot rc $rc"

# new month resets the total and clears the alert
dev 2000000000 0
run 2027-01-01; rc=$?
[ $rc = 0 ] && grep -q 'month_mb=1000 ' "$T/out" && [ ! -e "$STATE_DIR/traffic-alert" ] && ok "new month resets total and clears alert" || no "new month rc $rc $(cat "$T/out")"

# exactly 249.9 GB does not alert; custom quota works
rm -rf "$STATE_DIR"; dev 0 0; run 2026-12-01; dev 249900000000 0; run 2026-12-02; rc=$?
[ $rc = 0 ] && ok "just under 250 GB: no alert" || no "under-limit rc $rc"
QUOTA_GB=100 run 2026-12-03; rc=$?
[ $rc = 3 ] && ok "QUOTA_GB=100: 249.9 GB alerts" || no "custom quota rc $rc"

# virtual interfaces are skipped; IFACES overrides
vdev() { printf 'h\nh\n    lo: 9 1 0 0 0 0 0 0 9 1 0 0 0 0 0 0\n  eth0: %s 1 0 0 0 0 0 0 %s 1 0 0 0 0 0 0\n   wg0: %s 1 0 0 0 0 0 0 %s 1 0 0 0 0 0 0\n veth1: 5000000000 1 0 0 0 0 0 0 5000000000 1 0 0 0 0 0 0\nbr-ab: 5000000000 1 0 0 0 0 0 0 5000000000 1 0 0 0 0 0 0\n' "$1" "$2" "${3:-0}" "${3:-0}" > "$T/dev"; }
rm -rf "$STATE_DIR"; vdev 0 0; run 2026-12-01; vdev 1000000000 2000000000; run 2026-12-02
grep -q 'in_mb=1000 out_mb=2000 month_mb=3000 ' "$T/out" && ok "wg0/veth/br- not counted, only eth0" || no "virtual: $(cat "$T/out")"
rm -rf "$STATE_DIR"; vdev 0 0; IFACES="eth0 wg0" run 2026-12-01; vdev 1000000000 2000000000 3000000000; IFACES="eth0 wg0" run 2026-12-02
grep -q 'in_mb=4000 out_mb=5000 ' "$T/out" && ok "IFACES counts only the listed ones" || no "IFACES: $(cat "$T/out")"

# bad input
PROC_NET_DEV=$T/missing run 2026-12-05; [ $? = 2 ] && ok "missing counters -> 2" || no "missing file"
QUOTA_GB=abc run 2026-12-05; [ $? = 2 ] && ok "bad QUOTA_GB -> 2" || no "bad quota"
echo "garbage" > "$STATE_DIR/traffic-state"; dev 5 5; run 2026-12-05; [ $? = 0 ] && ok "corrupt state restarts cleanly" || no "corrupt state"

[ $fail = 0 ] && echo "ALL OK" || { echo "FAILED"; exit 1; }
