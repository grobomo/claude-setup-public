#!/bin/sh
# check-unit-drift.sh (#529, part of #224): alert only, never fixes.
# For each unit file shipped in modules/ (.service .timer .path
# .socket .target) that is also installed in ~/.config/systemd/user:
# fail if the installed copy differs from every module copy, and
# fail for every file in a UNIT.d drop-in dir. A unit that is not
# installed is not drift. The installer's %h/claude-setup -> repo
# root rewrite is not drift. One output line per problem.
# Also (#897): two installers write their units from a heredoc, so
# no module copy exists. Render each into a temp dir (UNIT_DIR,
# NO_SYSTEMCTL=1: no config, state or systemctl touched) and compare
# with the installed unit of the same name. Not installed = fine.
# The installers bake `command -v gh/python3` into the units, so
# render with the PATH the health service runs with (#902), not the
# caller's: a gh shim first on a shell PATH is not drift.
# The installers are named in unit-installers.list beside them (#1144;
# tools/deploy-main reads the same list).
# Test hooks: HOME (user dir root), DRIFT_MODULES (dir of units),
# DRIFT_INSTALLERS (dir of the installers + list), DRIFT_RENDER_PATH,
# DRIFT_ALLOW (allow file).
# Also (#2496): a regular unit file directly in the user dir that no
# module ships, no listed installer renders and the allow file
# (check-unit-drift.allow: one name per line, # comments) does not
# name is an orphan: "orphan unit: NAME (no repo source)". Alert
# only: nothing is disabled or deleted.
# Also (#2534): a NAME.timer listed in modules/cutover/retire-timers.txt
# (DRIFT_RETIRE overrides the path), and its NAME.service, wait on the
# Phase 6 retire, not an orphan: one info line, no failure.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
mods=${DRIFT_MODULES:-$here/../../..}
udir=${HOME:?}/.config/systemd/user
# The installer rewrites %h/claude-setup to the absolute repo root
# (the dir above modules/) on purpose; undo that before comparing.
root=$(cd "$mods/.." && pwd)
rootre=$(printf %s "$root" | sed 's/[][\.*^$|]/\\&/g')
inst=${DRIFT_INSTALLERS:-$mods/claude/gsu-run}
# Same as Environment=PATH in run-health-checks.service (%h=$HOME).
rpath=${DRIFT_RENDER_PATH:-$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin}
bad=0 n=0
names=$(find "$mods" -type f \( -name '*.service' -o -name '*.timer' \
  -o -name '*.path' -o -name '*.socket' -o -name '*.target' \) \
  -exec basename {} \; | sort -u)
for u in $names; do
  if [ -f "$udir/$u" ]; then
    n=$((n+1))
    same=0
    # shellcheck disable=SC2044  # unit file paths have no spaces
    for m in $(find "$mods" -type f -name "$u"); do
      sed "s|$rootre|%h/claude-setup|g" "$udir/$u" | cmp -s "$m" - && { same=1; break; }
    done
    [ $same = 1 ] || { echo "$u differs"; bad=1; }
  fi
  if [ -d "$udir/$u.d" ]; then
    for f in $(find "$udir/$u.d" -type f | sort); do
      echo "$u drop-in: ${f#"$udir/$u.d/"}"; bad=1
    done
  fi
done
rt=$(mktemp -d)
trap 'rm -rf "$rt"' EXIT INT TERM
list=/dev/null
[ -f "$inst/unit-installers.list" ] && list=$inst/unit-installers.list
while read -r i; do
  case $i in ''|'#'*) continue ;; esac
  [ -f "$inst/$i" ] || continue
  mkdir "$rt/$i"
  if ! PATH=$rpath UNIT_DIR="$rt/$i" NO_SYSTEMCTL=1 sh "$inst/$i" >/dev/null 2>&1; then
    echo "$i: could not render units"; bad=1; continue
  fi
  for f in "$rt/$i"/*; do
    u=$(basename "$f")
    [ -f "$udir/$u" ] || continue
    n=$((n+1))
    cmp -s "$f" "$udir/$u" || { echo "$u differs from $i"; bad=1; }
  done
done <"$list"
allow=${DRIFT_ALLOW:-$here/check-unit-drift.allow}
known=$( { printf '%s\n' "$names"
  find "$rt" -type f -exec basename {} \;
  [ -f "$allow" ] && sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$allow"
} | sort -u)
retire=${DRIFT_RETIRE:-$mods/cutover/retire-timers.txt}
waited=
for f in "$udir"/*.service "$udir"/*.timer "$udir"/*.path \
  "$udir"/*.socket "$udir"/*.target; do
  if [ ! -f "$f" ] || [ -L "$f" ]; then continue; fi
  u=$(basename "$f")
  printf '%s\n' "$known" | grep -qxF -- "$u" && continue
  nm=${u%.*}
  if [ -f "$retire" ] && sed 's/#.*//; s/[[:space:]]//g' "$retire" \
    | grep -qxF -- "$nm.timer"; then
    case " $waited " in *" $nm "*) ;; *)
      echo "waits on Phase 6 retire (#2148): $nm"; waited="$waited $nm" ;;
    esac
    continue
  fi
  echo "orphan unit: $u (no repo source)"; bad=1
done
[ $bad = 0 ] && echo "unit drift: $n installed module units match, no drop-ins, no orphans"
exit $bad
