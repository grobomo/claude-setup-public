#!/bin/bash
# Lint (#3885, part of #1728): two queue cards whose gsu-file scripts
# name the same /etc/credstore/ path need a '# needs: N' line joining
# them, so the order is fixed (writer first, reader second).
# QUEUE_DIR and QUEUE_ROOT (where gsu-file sources live) can be
# overridden for fixtures. Prints FAIL lines; exit 1 on any.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
lint() { # lint QUEUE_DIR ROOT
  local q=$1 r=$2 f c s p bad=0 a b
  local map; map=$(mktemp)
  for f in "$q"/*.steps; do
    [ -e "$f" ] || continue
    c=$(basename "$f" .steps)
    while read -r k s _; do
      if [ "$k" != gsu-file ] || [ ! -f "$r/$s" ]; then continue; fi
      grep -oE '/etc/credstore/[A-Za-z0-9._-]+' "$r/$s" | sort -u |
        while read -r p; do echo "$p $c"; done
    done <"$f"
  done | sort -u >"$map"
  while read -r p a; do
    while read -r p2 b; do
      if [ "$p" != "$p2" ] || ! [ "$a" \< "$b" ]; then continue; fi
      if ! grep -qE "^# needs:( [0-9]+)* $b( |\$)" "$q/$a.steps" &&
         ! grep -qE "^# needs:( [0-9]+)* $a( |\$)" "$q/$b.steps"; then
        echo "FAIL cards $a and $b both name $p: add '# needs:' line"
        bad=1
      fi
    done <"$map"
  done <"$map"
  rm -f "$map"
  return $bad
}
if [ "${1:-}" != --self-test ]; then
  lint "${QUEUE_DIR:-$D/wiki/queue}" "${QUEUE_ROOT:-$D}"
  exit $?
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir -p "$T/q" "$T/r"
echo 'echo x >/etc/credstore/tok' >"$T/r/a.sh"
echo 'cat /etc/credstore/tok' >"$T/r/b.sh"
echo 'echo hi' >"$T/r/c.sh"
printf '# a\ngsu-file a.sh /opt/a.sh h\n' >"$T/q/10.steps"
printf '# b\ngsu-file b.sh /opt/b.sh h\n' >"$T/q/20.steps"
lint "$T/q" "$T/r" >/dev/null; t "same path, no needs fails" 1 $?
printf '# b\n# needs: 10\ngsu-file b.sh /opt/b.sh h\n' >"$T/q/20.steps"
lint "$T/q" "$T/r" >/dev/null; t "needs line passes" 0 $?
printf '# b\ngsu-file c.sh /opt/b.sh h\n' >"$T/q/20.steps"
lint "$T/q" "$T/r" >/dev/null; t "different path passes" 0 $?
lint "$D/wiki/queue" "$D" >/dev/null; t "real queue passes" 0 $?
exit $fail
