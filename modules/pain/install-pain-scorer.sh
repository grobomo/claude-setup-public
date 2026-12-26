#!/bin/sh
# install-pain-scorer.sh: root install of the pain scorer drafts
# (#3107, part of #1728). Not run by CI; a later gsu card applies it.
#
# Usage (as root): sh install-pain-scorer.sh
# Copies scorer/pain-scorer.sysusers.conf -> /etc/sysusers.d/pain-scorer.conf
#         scorer/pain-scorer.tmpfiles.conf -> /etc/tmpfiles.d/pain-scorer.conf
#         scorer/pain-scorer.service, scorer/pain-scorer.timer
#         scorer/pain-report.sysusers.conf -> /etc/sysusers.d/pain-report.conf
#         scorer/pain-report-reader.service (#3226)
#         -> /etc/systemd/system/ (all 0644, root-owned), then creates
# the user and state dir. Does not enable or start the unit or timer
# (a later gsu step enables the timer). Safe to re-run.
# Env (tests): ROOT (path prefix), SKIP_APPLY=1 (copy only; without it
# the owner check of /run/pain-rewards runs too).
set -eu
if [ "$(id -u)" = 0 ]; then
  [ -z "${ROOT:-}${SKIP_APPLY:-}" ] || { echo "ROOT/SKIP_APPLY refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)/scorer
for f in pain-scorer.sysusers.conf pain-scorer.tmpfiles.conf pain-scorer.service pain-scorer.timer pain-report.sysusers.conf pain-report-reader.service; do
  [ -f "$HERE/$f" ] || { echo "Missing $HERE/$f" >&2; exit 1; }
done
# Refuse symlinks (decision 0069): a root copy that follows one can
# write outside its target. Check everything before any copy.
nolink() { [ -L "$1" ] && { echo "refused: $1 is a symlink" >&2; exit 1; }; return 0; }
D1=$R/etc/sysusers.d; D2=$R/etc/tmpfiles.d; D3=$R/etc/systemd/system
T1=$D1/pain-scorer.conf; T2=$D2/pain-scorer.conf; T3=$D3/pain-scorer.service; T4=$D3/pain-scorer.timer
T5=$D1/pain-report.conf; T6=$D3/pain-report-reader.service
for f in pain-scorer.sysusers.conf pain-scorer.tmpfiles.conf pain-scorer.service pain-scorer.timer pain-report.sysusers.conf pain-report-reader.service; do
  nolink "$HERE/$f"
done
nolink "$HERE"
for p in "$D1" "$D2" "$D3" "$T1" "$T2" "$T3" "$T4" "$T5" "$T6" "$T1.tmp" "$T2.tmp" "$T3.tmp" "$T4.tmp" "$T5.tmp" "$T6.tmp"; do
  nolink "$p"
done
mkdir -p "$D1" "$D2" "$D3"
cp_atomic() { install -m 0644 "$1" "$2.tmp" && mv "$2.tmp" "$2"; }
cp_atomic "$HERE/pain-scorer.sysusers.conf" "$T1"
cp_atomic "$HERE/pain-scorer.tmpfiles.conf" "$T2"
cp_atomic "$HERE/pain-scorer.service" "$T3"
cp_atomic "$HERE/pain-scorer.timer" "$T4"
cp_atomic "$HERE/pain-report.sysusers.conf" "$T5"
cp_atomic "$HERE/pain-report-reader.service" "$T6"
if [ -z "${SKIP_APPLY:-}" ]; then
  if [ -z "${ROOT:-}" ]; then
    systemd-sysusers /etc/sysusers.d/pain-scorer.conf
    systemd-sysusers /etc/sysusers.d/pain-report.conf
    systemd-tmpfiles --create /etc/tmpfiles.d/pain-scorer.conf
    systemctl daemon-reload
  fi
  got=$(stat -c '%U:%G %a' "$R/run/pain-rewards" 2>&1) || got="stat failed: $got"
  [ "$got" = "pain-scorer:pain-rewards 2750" ] || {
    echo "bad $R/run/pain-rewards: $got (want pain-scorer:pain-rewards 2750)" >&2
    exit 1
  }
fi
echo "Done: pain-scorer drafts installed (unit and timer not enabled)"
