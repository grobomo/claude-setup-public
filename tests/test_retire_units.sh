#!/bin/bash
# Tests for modules/claude/continuous-work/retire-units.sh (#2574).
# Temp UNIT_DIR and a fake systemctl that logs its args.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/modules/claude/continuous-work/retire-units.sh"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/d" "$T/u/sub" "$T/x"
printf '#!/bin/bash\necho "$*" >>"%s/log"\n' "$T" >"$T/sc"
chmod +x "$T/sc"; : >"$T/log"
printf '# comment\n\nold-a cleanups.timer 11\n' >"$T/d/old-a"
echo 'gone-b cleanups.timer 12' >"$T/d/gone-b"
echo 'old-c run-health-checks.timer 13' >"$T/d/old-c"
echo '../x cleanups.timer 14' >"$T/d/bad"
echo '[Timer]' >"$T/u/old-a.timer"
echo '[Service]' >"$T/u/old-a.service"
echo '[Service]' >"$T/u/old-c.service"
echo 'old-p cleanups.timer 15' >"$T/d/old-p"
echo '[Timer]' >"$T/u/old-p.timer"
echo '[Service]' >"$T/u/old-p.service"
echo '[Path]' >"$T/u/old-p.path"
echo keep >"$T/x.timer"; echo keep >"$T/u/keep.timer"
OUT=$(SYSTEMCTL=$T/sc "$S" "$T/d" "$T/u" 2>&1); RC=$?
chk "rc 0" '[ $RC = 0 ]'
chk "present unit disabled" 'grep -qx -- "--user disable --now old-a.timer" $T/log'
chk "present unit files removed" '[ ! -e $T/u/old-a.timer ] && [ ! -e $T/u/old-a.service ]'
chk "retired line printed" 'grep -qx "old-a retired (#11)" <<<"$OUT"'
chk "service-only unit retired too" '[ ! -e $T/u/old-c.service ] && grep -qx "old-c retired (#13)" <<<"$OUT"'
chk ".path unit: timer gone, service+path kept" '[ ! -e $T/u/old-p.timer ] && [ -e $T/u/old-p.service ] && [ -e $T/u/old-p.path ]'
chk "absent unit: prints nothing" '! grep -q gone-b <<<"$OUT" && ! grep -q -- "disable.*gone-b" $T/log'
chk "../x refused" 'grep -qx "refused ../x" <<<"$OUT"'
chk "nothing outside UNIT_DIR touched" '[ -e $T/x.timer ] && [ -e $T/u/keep.timer ] && ! grep -q "x.timer" $T/log'
chk "daemon-reload once" '[ "$(grep -c daemon-reload $T/log)" = 1 ]'
: >"$T/log"
OUT=$(SYSTEMCTL=$T/sc "$S" "$T/d" "$T/u" 2>&1); RC=$?
chk "second run: no change, no reload" '[ $RC = 0 ] && ! grep -q daemon-reload $T/log'
chk "second run: prints nothing" '[ -z "$OUT" ] || [ "$OUT" = "refused ../x" ]'
chk "second run: .path service still kept" '[ -e $T/u/old-p.service ] && [ -e $T/u/old-p.path ]'
echo "passed $P, failed $F"; [ $F = 0 ]
