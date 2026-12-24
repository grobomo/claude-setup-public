#!/bin/bash
# #2615 (part of #1728): a tools/local-tests.d/*readme-parts*.conf maps
# a module folder (trailing /), never a README.md path, so a change to
# any file in the module runs the readme-parts test. RP_CONF_DIR
# overrides the dir (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
C=${RP_CONF_DIR:-$D/tools/local-tests.d}
fail=0
n=0
for f in "$C"/*readme-parts*.conf; do
  [ -f "$f" ] || continue
  n=$((n + 1))
  bad=$(grep -v '^#' "$f" | cut -f1 | grep -E '(^|/)README\.md$')
  if [ -n "$bad" ]; then
    echo "FAIL: $(basename "$f") maps README.md, use the folder: $bad"
    fail=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL: no readme-parts conf found"; fail=1; }
[ $fail = 0 ] && echo "ok: $n readme-parts confs map folders"
exit $fail
