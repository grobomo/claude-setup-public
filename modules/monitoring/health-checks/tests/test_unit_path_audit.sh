#!/bin/sh
# #535: every systemd .service under modules/ is audited for the
# PATH bug class (#525, #531): a script runs a tool that lives in
# ~/.local/bin (claude, gh) by bare name, and systemd's default
# user PATH lacks that directory.
# Each .service carries its own marker line (#2174, 0065 style):
#  # path-audit: needs      PATH line exactly once.
#  # path-audit: ok REASON  audited, does not need it.
# A .service with no marker fails: audit it, then mark it.
# Usage: sh modules/monitoring/health-checks/tests/test_unit_path_audit.sh
set -eu
R=${REPO_ROOT:-$(cd "$(dirname "$0")/../../../.." && pwd)}
WANT='Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin'
fails=0
for f in $(cd "$R/modules" && find . -name '*.service' | sed 's|^\./||;s|\.service$||' | sort); do
  file=$R/modules/$f.service
  n=$(grep -cxF "$WANT" "$file" || true)
  m=$(grep -m1 '^# path-audit: ' "$file" | sed 's/^# path-audit: //' || true)
  case $m in
  needs)
    if [ "$n" = 1 ]; then echo "ok   $f has PATH once"
    else echo "FAIL $f needs the PATH line once, has $n"; fails=$((fails+1)); fi ;;
  "ok "?*) echo "ok   $f audited, no PATH needed" ;;
  *) echo "FAIL $f is not audited: add '# path-audit: needs' or '# path-audit: ok REASON'"; fails=$((fails+1)) ;;
  esac
done
echo "failed $fails"
[ "$fails" = 0 ]
