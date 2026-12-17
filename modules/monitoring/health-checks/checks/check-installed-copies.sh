#!/bin/sh
# check-installed-copies.sh (#893, part of #224): alert only, never
# fixes. Some installers COPY a repo file into ~/.claude (not run from
# the repo), so a later merge leaves the copy stale (#888). Such an
# installer marks itself with a line "# installed-copies: --check-copies"
# and answers `--check-copies` with one line per stale copy and exit 1
# (nothing installed = exit 0). This check finds the marked installers
# (modules/*/*/install-*.sh) and runs each: the installer is the one
# place that knows its copy list. Fix by hand: re-run the installer.
# Units are covered by check-unit-drift.sh, worker bin copies by
# check-worker-setup-drift.sh. Page: wiki/inventory/installed-copies.md
# Test hook: COPIES_MODULES (dir that holds the module dirs).
set -u
here=$(cd "$(dirname "$0")" && pwd)
mods=${COPIES_MODULES:-$here/../../..}
bad=0 n=0
for f in $(grep -l '^# installed-copies: --check-copies' "$mods"/*/*/install-*.sh 2>/dev/null | sort); do
  n=$((n+1))
  out=$(sh "$f" --check-copies </dev/null 2>&1) || { bad=1; [ -n "$out" ] || out="$f: --check-copies failed"; printf '%s\n' "$out"; }
done
[ $bad = 0 ] && echo "installed copies: $n installers checked, all current"
exit $bad
