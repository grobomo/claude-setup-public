#!/bin/sh
# scan-cis-compliance.sh v1
# Checks this server against a security benchmark (default: CIS Server
# Level 1) with OpenSCAP, the scanner shipped by your distro. SCAN ONLY:
# it changes no settings. Saves an HTML report and a list of failed rules.
#
# Usage:  sh scan-cis-compliance.sh [PROFILE]
#   PROFILE: default cis_server_l1. "list" shows the profiles available.
# Run as your normal user; it asks for your sudo password itself
# (some checks read root-only files).
#
# Steps: installs openscap-scanner + scap-security-guide from your distro
# repo if missing (asks first); checks memory; runs the scan; prints the
# counts; saves results in /var/lib/claude-setup/openscap/<time>/.
# REPORT=1: also try an HTML report (can fail and use lots of memory).
# Supported: RHEL-family with dnf (AlmaLinux, Rocky, RHEL, CentOS Stream,
# Fedora): the distro ships the content as ssg-<id><major>-ds.xml.
# Env: ASSUME_YES=1 (install without asking), MIN_MEM_MB (default 300).
# All screen text fits a 38-character-wide phone screen.
set -eu

VER=v1
NAME=scan-cis-compliance.sh
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
say() { for t in "$@"; do echo "$t"; done; }
fail() { box "PROBLEM:" "$@" "" "Screenshot this screen and" "send it to your server admin."; exit 1; }

PROFILE=${1:-cis_server_l1}
case "$PROFILE" in *[!a-z0-9_]*)
  box "HOW TO RUN THIS SCRIPT" "" "sh $NAME" "  (CIS Server Level 1)" "sh $NAME list" "  (other profiles)"; exit 2 ;;
esac

if [ "$(id -u)" != 0 ]; then
  command -v sudo >/dev/null 2>&1 || fail "This needs root, and sudo" "is not installed."
  say "Type your sudo password (your" "normal password) if asked:"
  exec sudo REPORT="${REPORT:-}" ASSUME_YES="${ASSUME_YES:-}" MIN_MEM_MB="${MIN_MEM_MB:-}" OUT_ROOT="${OUT_ROOT:-}" sh "$0" "$@"
fi

# --- content -----------------------------------------------------
box "STEP 1 of 3: SCANNER"
command -v dnf >/dev/null 2>&1 || fail "Needs dnf (RHEL family)."
[ -r /etc/os-release ] || fail "No /etc/os-release."
# shellcheck disable=SC1091
. /etc/os-release
DS=/usr/share/xml/scap/ssg/content/ssg-${ID}${VERSION_ID%%.*}-ds.xml
if ! command -v oscap >/dev/null 2>&1 || [ ! -f "$DS" ]; then
  say "Needs 2 packages from your" "distro repo: openscap-scanner," "scap-security-guide."
  if [ "${ASSUME_YES:-}" != 1 ]; then
    say "Install them now? Type yes:"
    read -r ans || ans=""
    [ "$ans" = yes ] || { box "Stopped. Nothing changed."; exit 3; }
  fi
  dnf install -y -q openscap-scanner scap-security-guide >/dev/null 2>&1 \
    || fail "Install failed." "Try: dnf install" "openscap-scanner" "scap-security-guide"
fi
[ -f "$DS" ] || fail "No content for this OS:" "$(basename "$DS")"
say "oscap: $(oscap --version | head -n 1 | awk '{print $NF}')" "content: $(basename "$DS")"

if [ "$PROFILE" = list ]; then
  say "" "Profiles:"
  oscap info --profiles "$DS" 2>/dev/null | sed 's/^xccdf_org.ssgproject.content_profile_//; s/:.*//' | sed 's/^/  /'
  exit 0
fi
PID=xccdf_org.ssgproject.content_profile_$PROFILE
oscap info --profiles "$DS" 2>/dev/null | grep -q "^$PID:" \
  || fail "Unknown profile: $PROFILE" "See: sh $NAME list"

# --- scan ----------------------------------------------------------
box "STEP 2 of 3: SCAN ($PROFILE)" "" "Takes a few minutes."
mem=$(awk '/^MemAvailable|^SwapFree/ {s+=$2} END {print int(s/1024)}' /proc/meminfo)
[ "$mem" -ge "${MIN_MEM_MB:-300}" ] || fail "Not enough free memory:" "${mem} MB (RAM + swap)," "need ${MIN_MEM_MB:-300} MB." "Close Claude and try again."
OUT=${OUT_ROOT:-/var/lib/claude-setup/openscap}/$(date +%Y%m%d-%H%M%S)
mkdir -p "$OUT"
rc=0
# No --report here: oscap's HTML report step can fail ("growing nodeset hit
# limit") and use far more memory than the scan. Optional: REPORT=1.
oscap xccdf eval --profile "$PID" --results "$OUT/results.xml" \
  "$DS" > "$OUT/scan.log" 2>&1 || rc=$?
# oscap exit codes: 0 all passed, 2 some rules failed, 1 error
[ $rc = 0 ] || [ $rc = 2 ] || fail "Scan error (exit $rc)." "Log: $OUT/scan.log"

# --- summary -------------------------------------------------------
# oscap writes "Rule\r\t<id>" (carriage return + tab): strip \r first.
tr -d '\r' < "$OUT/scan.log" | awk -F'\t' '/^Rule\t/ {r=$2} /^Result\t/ && $2=="fail" {print r}' \
  | sed 's/^xccdf_org.ssgproject.content_rule_//' > "$OUT/failed-rules.txt"
counts=$(tr -d '\r' < "$OUT/scan.log" | awk -F'\t' '/^Result\t/ {c[$2]++} END {for (k in c) printf "%s %s\n", k, c[k]}' | sort)
if [ "${REPORT:-}" = 1 ]; then
  oscap xccdf generate report "$OUT/results.xml" > "$OUT/report.html" 2>> "$OUT/scan.log" \
    || { rm -f "$OUT/report.html"; say "HTML report failed (see scan.log);" "results.xml is complete."; }
fi
box "STEP 3 of 3: RESULT"
say "Copy the lines between the" "scissors and send them to" "Claude:"
echo "---8<---"
echo "$NAME $VER $PROFILE"
echo "$counts"
echo "failed rules: $(wc -l < "$OUT/failed-rules.txt" | tr -d ' ')"
echo "saved: $OUT"
echo "---8<---"
