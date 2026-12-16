#!/bin/bash
# Test bodies are single-quoted on purpose and run via eval in t(), so $rc, $sum and $T expand there; shellcheck cannot see that use.
# shellcheck disable=SC2016,SC2034
# Tests ../pin-browser-tar.sh (#874) with fake paths (PIN_TEST=1); runs as
# any user: the tar is owned by the current user, "wrong owner" = another name.
S=$(cd "$(dirname "$0")/.." && pwd)/pin-browser-tar.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
me=$(id -un); pass=0; fail=0
run() { rm -rf "$T/o"; PIN_TEST=1 PIN_ROOT_OK=1 PIN_CONF="$T/conf" PIN_TAR="$T/d/t.tar" PIN_OUT="$T/o/env" sh "$S" 2>&1; }
t() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 ($out)"; fail=$((fail+1)); fi; }
mkdir "$T/d"; chmod 755 "$T/d"; echo data > "$T/d/t.tar"; chmod 644 "$T/d/t.tar"
printf 'USER=boss\nPLANUSER=%s\n' "$me" > "$T/conf"
sum=$(sha256sum "$T/d/t.tar" | cut -d' ' -f1)
out=$(run); rc=$?
t "1 ok: exit 0, env has owner and sha" '[ $rc = 0 ] && [ "$(cat $T/o/env)" = "BROWSER_TAR_OWNER=$me
BROWSER_TAR_SHA256=$sum" ] && [ "$(stat -c %a $T/o/env)" = 644 ]'
printf 'PLANUSER=nobody_x\n' > "$T/conf"
out=$(run); rc=$?
t "2 wrong owner refused, nothing written" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
printf 'PLANUSER=%s\n' "$me" > "$T/conf"; chmod 775 "$T/d"
out=$(run); rc=$?
t "3 group-writable dir refused" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
chmod 755 "$T/d"; chmod 666 "$T/d/t.tar"
out=$(run); rc=$?
t "4 world-writable tar refused" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
chmod 644 "$T/d/t.tar"; rm "$T/d/t.tar"
out=$(run); rc=$?
t "5 missing tar refused" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
echo data > "$T/d/t.tar"; rm "$T/conf"
out=$(run); rc=$?
t "6 no conf refused" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
out=$(PIN_CONF="$T/conf" PIN_TAR="$T/d/t.tar" PIN_OUT="$T/o/env" sh "$S" 2>&1); rc=$?
t "7 overrides ignored without PIN_TEST (needs real root/paths)" '[ $rc = 2 ] && [ ! -e $T/o/env ]'
mkdir "$T/bin"; printf '#!/bin/sh\necho 0\n' > "$T/bin/id"; chmod +x "$T/bin/id"
out=$(PATH="$T/bin:$PATH" PIN_TEST=1 PIN_CONF="$T/conf" PIN_TAR="$T/d/t.tar" PIN_OUT="$T/o/env" sh "$S" 2>&1); rc=$?
t "8 PIN_TEST overrides refused when root (fake id), nothing written" '[ $rc = 2 ] && [ ! -e $T/o/env ] && echo "$out" | grep -q "as root"'
printf 'PLANUSER=%s\n' "$me" > "$T/conf"
mv "$T/d/t.tar" "$T/real.tar"; ln -s "$T/real.tar" "$T/d/t.tar"
out=$(run); rc=$?
t "9 symlinked tar refused" '[ $rc = 2 ] && [ ! -e $T/o/env ] && echo "$out" | grep -q symlink'
rm "$T/d/t.tar"; mv "$T/real.tar" "$T/d/t.tar"; mv "$T/d" "$T/realdir"; ln -s "$T/realdir" "$T/d"
out=$(run); rc=$?
t "10 symlinked folder refused" '[ $rc = 2 ] && [ ! -e $T/o/env ] && echo "$out" | grep -q symlink'
echo "$pass pass, $fail fail"; [ $fail = 0 ]
