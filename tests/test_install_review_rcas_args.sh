#!/bin/sh
# #2964: install-review-rcas.sh refuses an argument that is
# not OWNER/NAME#N and writes no env file for it.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
D=$T/modules
mkdir -p "$D/monitoring/review-rcas" \
  "$D/claude/weekly-report" "$T/bin" "$T/h"
cp "$R/modules/monitoring/review-rcas/install-review-rcas.sh" \
  "$D/monitoring/review-rcas/"
echo 'exit 0' > "$D/claude/weekly-report/install-weekly-report.sh"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemctl"
chmod +x "$T/bin/systemctl"
E=$T/h/.config/claude-setup/review-rcas.env
F=0
run() { HOME=$T/h PATH=$T/bin:$PATH sh \
  "$D/monitoring/review-rcas/install-review-rcas.sh" "$@" \
  >"$T/out" 2>&1; }
for bad in install 'o/n#' 'o#5' 'o/n#5 x'; do
  if run "$bad"; then echo "FAIL: '$bad' accepted"; F=1
  else echo "ok: '$bad' refused"; fi
done
if [ -e "$E" ]; then echo "FAIL: env file written"; F=1
else echo "ok: no env file"; fi
if run 'own-er/re.po#12' && grep -qx \
  'REVIEW_ISSUE=own-er/re.po#12' "$E"
then echo "ok: good issue passes"
else echo "FAIL: good issue"; cat "$T/out"; F=1; fi
if run; then echo "ok: no argument passes"
else echo "FAIL: no argument"; F=1; fi
exit $F
