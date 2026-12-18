#!/bin/bash
# #1428: renderer builds the missing INDEX.md (throwaway tree).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
mkdir -p "$T/wiki/howto"
printf '# Home\n[index](INDEX.md)\n' > "$T/wiki/README.md"
printf '# A\n<!-- Index: Do A || note -->\n' > "$T/wiki/howto/a.md"
python3 -I "$D/modules/wiki-viewer/render-wiki-as-html.py" "$T/wiki" "$T/out"
rc=$?
[ $rc -eq 0 ] && echo "ok   exit 0" || { echo "FAIL exit $rc"; fail=1; }
grep -q 'Do A' "$T/out/INDEX.html" && echo "ok   index lists page" || { echo "FAIL index lists page"; fail=1; }
[ ! -e "$T/wiki/INDEX.md" ] && echo "ok   source untouched" || { echo "FAIL source untouched"; fail=1; }
exit $fail
