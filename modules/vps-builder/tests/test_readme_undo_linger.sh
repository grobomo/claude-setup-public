#!/bin/bash
# Rule (#4468): every role whose tasks run "loginctl enable-linger"
# has a README Undo box that runs disable-linger, then
# terminate-user, then userdel -r (else userdel can fail while the
# user manager still runs). Text check, no container.
HERE=$(cd "$(dirname "$0")/.." && pwd)
R=$HERE/README.md; fail=0; n=0
roles=$(grep -rl 'loginctl enable-linger' "$HERE/roles" \
  --include='*.yml' | sed "s|$HERE/roles/||; s|/.*||" | sort -u)
for role in $roles; do
  n=$((n+1))
  box=$(awk -v r="- \`$role\`:" 'index($0,r)==1&&/Undo:/{f=1;next}
    f&&/^- `/{exit} f' "$R")
  d=$(echo "$box" | grep -n 'loginctl disable-linger' | head -1 | cut -d: -f1)
  t=$(echo "$box" | grep -n 'loginctl terminate-user' | head -1 | cut -d: -f1)
  u=$(echo "$box" | grep -n 'userdel -r' | head -1 | cut -d: -f1)
  if [ -n "$d" ] && [ -n "$t" ] && [ -n "$u" ] && [ "$d" -lt "$t" ] && [ "$t" -lt "$u" ]; then
    echo "PASS  $role undo turns linger off before userdel"
  else
    echo "FAIL  $role undo: need disable-linger, terminate-user, userdel -r in order"; fail=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL  no role with enable-linger found"; fail=1; }
exit $fail
