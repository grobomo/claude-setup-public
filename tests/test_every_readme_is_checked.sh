#!/bin/bash
# #2465 (part of #1728): every README outside wiki/ is in the LIST of
# tests/test_readmes_name_their_parts.sh, or has a skip line
# "PATH<TAB>REASON" in tests/readme-checks-skip.txt. A reason
# "checked by tests/test_X.sh" passes only if that test exists and
# names the README path. A skip line for a README that is gone, or
# one that is also in the LIST, fails (stale). ROOT overrides the
# repo root and SKIP the skip file (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
S=${SKIP:-$D/tests/readme-checks-skip.txt}
T=$D/tests/test_readmes_name_their_parts.sh
listed=$(awk "/^LIST='/{f=1;next} /^'\$/{f=0} f{print \$1}" "$T" | sort -u)
fail=0 n=0
while IFS= read -r r; do
  [ -n "$r" ] || continue
  n=$((n+1))
  if grep -qxF -- "$r" <<<"$listed"; then continue; fi
  line=$(awk -F'\t' -v p="$r" '$1==p{print; exit}' "$S" 2>/dev/null)
  if [ -z "$line" ]; then
    echo "FAIL: $r is not in the LIST of test_readmes_name_their_parts.sh and has no line in tests/readme-checks-skip.txt"; fail=1; continue
  fi
  reason=${line#*$'\t'}
  if [ "$reason" = "$line" ] || [ -z "${reason// /}" ]; then
    echo "FAIL: skip line for $r has no reason"; fail=1; continue
  fi
  case $reason in
    "checked by "*)
      t=${reason#checked by }; t=${t%% *}
      [ -f "$D/$t" ] || { echo "FAIL: $r: $t does not exist"; fail=1; continue; }
      grep -qF -- "$r" "$D/$t" || { echo "FAIL: $r: $t does not name it"; fail=1; };;
  esac
done < <(git -C "$D" ls-files '*README.md' | grep -v '^wiki/')
if [ -f "$S" ]; then
  while IFS=$'\t' read -r p reason; do
    case $p in ''|'#'*) continue;; esac
    [ -f "$D/$p" ] || { echo "FAIL: stale skip line, $p is gone"; fail=1; continue; }
    git -C "$D" ls-files --error-unmatch "$p" >/dev/null 2>&1 || { echo "FAIL: stale skip line, $p is not tracked"; fail=1; continue; }
    grep -qxF -- "$p" <<<"$listed" && { echo "FAIL: stale skip line, $p is in the LIST"; fail=1; }
  done < "$S"
fi
[ $fail = 0 ] && echo "ok: all $n READMEs are listed or skipped with a reason"
exit $fail
