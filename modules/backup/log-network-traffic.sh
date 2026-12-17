#!/usr/bin/env bash
# log-network-traffic.sh: daily traffic log and quota alert (card #1103,
# plan wiki/plans/backup-and-recovery.md phase 4, "Bandwidth budget").
#
# Reads the byte counters in /proc/net/dev (in + out: the provider counts
# both). Virtual interfaces are skipped by name (lo, wg*, tun*, tap*, veth*,
# br-*, virbr*, podman*, docker*, cni*): tunnel and container traffic also
# crosses the real NIC, so counting both would count it twice. IFACES
# (space-separated) overrides this: count only those interfaces. Those counters restart at 0 on reboot, so
# the script keeps the last reading and adds only the difference; a
# counter lower than the last reading means a reboot, and the whole new
# value is counted. The month total restarts when the month changes. The
# first run after the 1st of the month may put up to one day of the old
# month's traffic into the new month: it errs on the safe side.
#
# Each run:
#   - appends one line to the traffic log (date, in, out, month total, percent)
#   - rewrites the one-line heartbeat file (for the "Claude status" heartbeat)
#   - at or above ALERT_PCT of the quota: prints "ALERT ..." on stderr,
#     writes the alert file, exits 3 (the caller, a daily timer, shows it).
#     Below it, the alert file is removed.
#
# Env: STATE_DIR (default ~/.local/state/claude-setup), PROC_NET_DEV (tests),
#   IFACES (default: all but virtual), QUOTA_GB (default 500, decimal GB), ALERT_PCT (default 50), NOW (tests:
#   date as YYYY-MM-DD).
# Files in STATE_DIR: traffic.log, traffic-state, traffic-heartbeat, traffic-alert.
# Exit: 0 ok; 2 unreadable counters or bad settings; 3 alert.
set -euo pipefail

STATE_DIR=${STATE_DIR:-${HOME:?}/.local/state/claude-setup}
DEV=${PROC_NET_DEV:-/proc/net/dev}
QUOTA_GB=${QUOTA_GB:-500}
ALERT_PCT=${ALERT_PCT:-50}
TODAY=${NOW:-$(date -u +%Y-%m-%d)}
die() { echo "log-network-traffic: $1" >&2; exit 2; }

case $QUOTA_GB$ALERT_PCT in *[!0-9]*|'') die "QUOTA_GB and ALERT_PCT must be whole numbers" ;; esac
[ "$QUOTA_GB" -gt 0 ] || die "QUOTA_GB must be above 0"
[ -r "$DEV" ] || die "cannot read $DEV"

# Sum receive (field 1) and transmit (field 9) bytes after the "iface:" colon.
read -r rx tx < <(awk -F: -v only="${IFACES:-}" 'BEGIN { m=split(only,o," "); for (i=1;i<=m;i++) want[o[i]]=1 }
  NR>2 { n=$1; gsub(/ /,"",n)
    if (m>0) { if (!(n in want)) next }
    else if (n ~ /^(lo|wg|tun|tap|veth|br-|virbr|podman|docker|cni)/) next
    split($2,f," "); r+=f[1]; t+=f[9] }
  END { printf "%.0f %.0f\n", r, t }' "$DEV")
case $rx$tx in *[!0-9]*|'') die "no counters found in $DEV" ;; esac

mkdir -p "$STATE_DIR"
STATE=$STATE_DIR/traffic-state
month=${TODAY%-*}; total=0; lrx=0; ltx=0; lmonth=$month
if [ -f "$STATE" ]; then
  read -r lmonth lrx ltx total < "$STATE" || true
  case $lmonth$lrx$ltx$total in *[!0-9-]*|'') lmonth=$month; lrx=0; ltx=0; total=0 ;; esac
fi
[ "$lmonth" = "$month" ] || total=0
# First run: no earlier reading, so count nothing yet (only start measuring).
if [ -f "$STATE" ]; then
  drx=$((rx - lrx)); [ "$drx" -ge 0 ] || drx=$rx
  dtx=$((tx - ltx)); [ "$dtx" -ge 0 ] || dtx=$tx
else
  drx=0; dtx=0
fi
total=$((total + drx + dtx))
echo "$month $rx $tx $total" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"

quota=$((QUOTA_GB * 1000000000))
pct=$((total * 100 / quota))
limit=$((quota * ALERT_PCT / 100))
mb() { echo $(($1 / 1000000)); }
line="$TODAY in_mb=$(mb "$drx") out_mb=$(mb "$dtx") month_mb=$(mb "$total") quota_pct=$pct"
echo "$line" >> "$STATE_DIR/traffic.log"
echo "traffic $month ${pct}% of ${QUOTA_GB} GB ($(mb "$total") MB), checked $TODAY" > "$STATE_DIR/traffic-heartbeat"

if [ "$total" -ge "$limit" ]; then
  msg="ALERT traffic $month: $(mb "$total") MB is ${pct}% of the ${QUOTA_GB} GB quota (alert at ${ALERT_PCT}%)"
  echo "$msg" > "$STATE_DIR/traffic-alert"
  echo "$msg" >&2
  exit 3
fi
rm -f "$STATE_DIR/traffic-alert"
echo "$line"
