#!/bin/bash
# Tests #4088: retire-units.sh runs reset-failed on each retired
# unit, also when its files are already gone. Fake systemctl, temp dir.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/modules/claude/continuous-work/retire-units.sh"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
mkdir -p "$T/d" "$T/u"
printf '#!/bin/bash\necho "$*" >>"%s/log"\n' "$T" >"$T/sc"
chmod +x "$T/sc"; : >"$T/log"
echo 'old-a cleanups.timer 1' >"$T/d/old-a"
echo 'gone-b cleanups.timer 2' >"$T/d/gone-b"
echo 'bad/x cleanups.timer 3' >"$T/d/bad"
echo '[Timer]' >"$T/u/old-a.timer"
echo "[Path]" >"$T/u/live-p.path"; echo "live-p cleanups.timer 4" >"$T/d/live-p"
SYSTEMCTL=$T/sc "$S" "$T/d" "$T/u" >/dev/null 2>&1
chk "present unit reset-failed" 'grep -qx -- "--user reset-failed old-a.timer old-a.service" $T/log'
chk "unit with files gone reset-failed" 'grep -qx -- "--user reset-failed gone-b.timer gone-b.service" $T/log'
chk "unit with .path: service state kept" 'grep -qx -- "--user reset-failed live-p.timer" $T/log'
chk "refused name not reset" '! grep -q "bad" $T/log'
echo "$P passed, $F failed"; [ $F = 0 ]
