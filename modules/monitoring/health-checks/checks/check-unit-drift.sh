#!/bin/sh
# check-unit-drift.sh (#529, part of #224): alert only, never fixes.
# For each unit file shipped in modules/ (.service .timer .path
# .socket .target) that is also installed in ~/.config/systemd/user:
# fail if the installed copy differs from every module copy, and
# fail for every file in a UNIT.d drop-in dir. A unit that is not
# installed is not drift. One output line per problem.
# Test hooks: HOME (user dir root), DRIFT_MODULES (dir of units).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
mods=${DRIFT_MODULES:-$here/../../..}
udir=${HOME:?}/.config/systemd/user
bad=0 n=0
names=$(find "$mods" -type f \( -name '*.service' -o -name '*.timer' \
  -o -name '*.path' -o -name '*.socket' -o -name '*.target' \) \
  -exec basename {} \; | sort -u)
for u in $names; do
  if [ -f "$udir/$u" ]; then
    n=$((n+1))
    same=0
    for m in $(find "$mods" -type f -name "$u"); do
      cmp -s "$m" "$udir/$u" && { same=1; break; }
    done
    [ $same = 1 ] || { echo "$u differs"; bad=1; }
  fi
  if [ -d "$udir/$u.d" ]; then
    for f in $(find "$udir/$u.d" -type f | sort); do
      echo "$u drop-in: ${f#"$udir/$u.d/"}"; bad=1
    done
  fi
done
[ $bad = 0 ] && echo "unit drift: $n installed module units match, no drop-ins"
exit $bad
