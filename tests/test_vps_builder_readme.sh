#!/bin/bash
# #2391: modules/vps-builder README names every top-level entry and every role.
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/vps-builder
F=${README:-$R/README.md}
fail=0
for p in "$R"/* "$R"/roles/*; do
  n=$(basename "$p")
  case $n in __pycache__|README.md|roles) continue;; esac
  [ -d "$p" ] && n=$n/
  # a role dir is named without the slash too
  if ! grep -qF -- "\`$n\`" "$F" && ! grep -qF -- "\`${n%/}\`" "$F"; then
    echo "FAIL: vps-builder README does not name $n"; fail=1
  fi
done
[ $fail = 0 ] && echo "ok: vps-builder README names every part"
# #4386: the "Undo, one role at a time" part has an Undo: line per role and
# no command line (a 4-space indented line) wider than 38 columns.
U=$(awk '/^### Undo, one role at a time/{f=1;next} f&&/^##/{exit} f' "$F")
if [ -z "$U" ]; then echo "FAIL: vps-builder README has no Undo part"; fail=1; fi
for p in "$R"/roles/*/; do
  n=$(basename "$p")
  if ! printf '%s\n' "$U" | grep -qF -- "- \`$n\`: Undo:"; then
    echo "FAIL: no Undo: line for role $n"; fail=1
  fi
done
long=$(printf '%s\n' "$U" | sed -n 's/^    //p' | awk 'length($0)>38')
if [ -n "$long" ]; then echo "FAIL: Undo command over 38 columns: $long"; fail=1; fi
[ $fail = 0 ] && echo "ok: every role has an Undo line, commands fit 38 columns"
exit $fail
