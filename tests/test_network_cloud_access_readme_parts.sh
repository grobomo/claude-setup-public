#!/bin/bash
# #2416: the READMEs of modules/network and modules/cloud-access
# name every part file (subfolders too, by file name), and every
# `name` that looks like a part file exists (none stale).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in network cloud-access; do
  M=${MODULES_DIR:-$D/modules}/$m
  r=$M/README.md
  [ -f "$r" ] || { echo "FAIL: $m README missing"; fail=1; continue; }
  for f in $(cd "$M" && find . -type f -not -name README.md -not -path '*/__pycache__/*' | sed 's#^\./##'); do
    grep -qF -- "\`${f##*/}\`" "$r" || { echo "FAIL: $m README does not name $f"; fail=1; }
  done
  for n in $(grep -oE '`[A-Za-z0-9_-][A-Za-z0-9_.-]*\.(py|sh|service|timer|json|example)`' "$r" | tr -d '`' | sort -u); do
    [ -n "$(find "$M" -name "$n")" ] || { echo "FAIL: $m README names $n, which does not exist"; fail=1; }
  done
done
[ $fail = 0 ] && echo "ok: READMEs name every part, none stale"
exit $fail
