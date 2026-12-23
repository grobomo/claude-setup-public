#!/bin/bash
# #2508: each README of clock, watchdog, agent-firewall, hooks/lib and
# hardening/logging names every tracked top-level part of its dir as a
# bullet head (`NAME` before the first colon of a "- " item, which may
# continue on the next indented lines). README_OVERRIDE=DIR=FILE swaps one
# README (mutation tests); DIR is the module path.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
# heads FILE: one bullet head per line (text before the first colon)
heads() {
  awk '/^- /{ if (h!="") print h; h=$0; next }
       /^  /{ if (h!="") h=h" "$0; next }
       { if (h!="") print h; h="" }
       END{ if (h!="") print h }' "$1" | sed 's/:.*//'
}
check() {
  local m=$1 rd=$2 hd n
  [ -f "$rd" ] || { echo "FAIL: $m: no README $rd"; fail=1; return; }
  hd=$(heads "$rd")
  for n in $(git -C "$D" ls-files "$m" | sed "s|^$m/||" |
    awk -F/ '{print ($2!="" ? $1"/" : $1)}' | sort -u); do
    [ "$n" = README.md ] && continue
    echo "$hd" | grep -qF -- "\`$n\`" ||
      { echo "FAIL: $m: no bullet head names $n"; fail=1; }
  done
}
for m in modules/clock modules/clock/jobs.d modules/clock/clock.service.d \
  modules/watchdog modules/watchdog/checks.d modules/agent-firewall \
  modules/agent-firewall/hooks modules/hooks/lib modules/hardening/logging; do
  rd=$D/$m/README.md
  case "$README_OVERRIDE" in "$m="*) rd=${README_OVERRIDE#*=} ;; esac
  check "$m" "$rd"
done
[ $fail = 0 ] && echo "ok: infra READMEs name every part"
exit $fail
