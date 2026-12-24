#!/usr/bin/env bash
# #2685: every timer that wiki/inventory/timers.tsv marks
# retire or fold, with no live unit file left in
# modules/claude/continuous-work, needs a retired-units.d
# file so the installer disables it on old hosts.
# Scope: the two ci timers folded into ci-health (#1889).
set -u
cd "$(dirname "$0")/.." || exit 1
D=modules/claude/continuous-work
fail=0
for n in role-agent-ci watch-ci-failures; do
  row=$(awk -F'\t' -v t="$n.timer" '$1==t' \
    wiki/inventory/timers.tsv)
  mark=$(printf '%s' "$row" | cut -f2)
  case $mark in retire|fold) ;; *)
    echo "FAIL $n: timers.tsv mark '$mark'"
    fail=1; continue ;;
  esac
  if [ -e "$D/$n.timer" ]; then
    echo "ok $n: live unit file, not retired"
    continue
  fi
  f=$D/retired-units.d/$n
  if [ -f "$f" ] && read -r a b c <"$f" &&
     [ "$a" = "$n" ] && [ -n "$b" ] && [ -n "$c" ]; then
    echo "ok $n: $f"
  else
    echo "FAIL $n: no valid $f"; fail=1
  fi
done
[ "$fail" = 0 ] && echo "PASS" || echo "FAILED"
exit "$fail"
