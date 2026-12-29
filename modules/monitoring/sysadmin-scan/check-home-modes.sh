#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-home-modes.sh: home dir not group/other writable; ~/.ssh 700; keys 600.
# Env: SCAN_HOME (default $HOME)
CHECK=home-modes; . "$(dirname "$0")/lib.sh"
h=${SCAN_HOME:-$HOME}
m=$(stat -c %a "$h" 2>/dev/null) || exit 0
case ${m: -2} in [2367]?|?[2367]) finding "home $h mode $m (group/other writable)" ;; esac
[ -d "$h/.ssh" ] || exit 0
m=$(stat -c %a "$h/.ssh")
[ "$m" = 700 ] || finding "$h/.ssh mode $m, want 700"
for f in "$h"/.ssh/id_* "$h"/.ssh/authorized_keys; do
  [ -f "$f" ] || continue
  case $f in *.pub) continue ;; esac
  m=$(stat -c %a "$f")
  case $m in 600|400) ;; *) finding "$f mode $m, want 600" ;; esac
done
exit 0
