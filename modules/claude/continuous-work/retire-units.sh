#!/bin/bash
# retire-units.sh DIR UNIT_DIR: retire user units folded into another
# timer (#2574, extends decision 0191). Each line of each file in DIR:
# "OLD NEW CARD"; blank lines and "#" lines are skipped. An OLD that
# is not ^[a-z0-9][a-z0-9-]*$ is refused ("refused NAME"). An OLD
# whose OLD.timer or OLD.service is in UNIT_DIR is disabled
# (SYSTEMCTL --user disable --now OLD.timer), both files are removed
# and "OLD retired (#CARD)" is printed; reset-failed runs on both
# unit names (#4088). daemon-reload runs once if
# anything changed. Exit 1 only if a remove fails.
# Env: SYSTEMCTL (default systemctl).
set -u
DIR=${1:?usage: retire-units.sh DIR UNIT_DIR}
UD=${2:?usage: retire-units.sh DIR UNIT_DIR}
SC=${SYSTEMCTL:-systemctl}
rc=0 changed=0
for f in "$DIR"/*; do
  [ -f "$f" ] || continue
  while read -r old _new card _rest; do
    case "$old" in ''|'#'*) continue ;; esac
    if ! [[ $old =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
      echo "refused $old"; continue
    fi
    # #4088: a failed old unit stays "not-found failed" until reset
    # (also when the files are long gone)
    # (the .service of a unit with a .path is live: keep its state)
    if [ -e "$UD/$old.path" ]; then u="$old.timer"; else u="$old.timer $old.service"; fi
    # shellcheck disable=SC2086
    $SC --user reset-failed $u >/dev/null 2>&1 || true
    # a unit with a .path still needs its .service (#2571)
    [ -e "$UD/$old.timer" ] ||
      { [ -e "$UD/$old.service" ] && ! [ -e "$UD/$old.path" ]; } ||
      continue
    $SC --user disable --now "$old.timer" >/dev/null 2>&1 || true
    if rm -f "$UD/$old.timer" &&
       { [ -e "$UD/$old.path" ] || rm -f "$UD/$old.service"; }; then
      changed=1; echo "$old retired (#${card:-?})"
    else
      echo "remove failed: $old"; rc=1
    fi
  done <"$f"
done
[ $changed = 0 ] || $SC --user daemon-reload >/dev/null 2>&1 || true
exit $rc
