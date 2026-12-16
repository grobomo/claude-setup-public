#!/bin/bash
# Tests for tools/sketch-draw (#350): one shape per call, whole
# sketch redrawn, bad input changes nothing. Reads pixels back from
# the PNG with python (stdlib zlib), so a drawing bug is caught.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/tools/sketch-draw
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# px FILE X Y -> "r g b" of that pixel
px() { python3 -I -c '
import sys, zlib, struct
d = open(sys.argv[1], "rb").read(); assert d[:8] == b"\x89PNG\r\n\x1a\n"
i = 8; idat = b""
while i < len(d):
    n, t = struct.unpack(">I4s", d[i:i+8]); b = d[i+8:i+8+n]
    if t == b"IHDR": w, h = struct.unpack(">II", b[:8])
    if t == b"IDAT": idat += b
    i += 12 + n
raw = zlib.decompress(idat); x, y = int(sys.argv[2]), int(sys.argv[3])
o = y * (w * 3 + 1) + 1 + x * 3
print(*raw[o:o+3])' "$@"; }
D=$T/s
out=$($S "$D" new 100 80); check "N1 new: blank white png, 0 shapes" '[[ "$out" == *"(0 shapes)" ]] && [ "$(px $D/sketch.png 50 40)" = "255 255 255" ]'
out=$($S "$D" rect 10 10 40 30 red fill); check "R1 filled red rect shows red inside, white outside" '[ "$(px $D/sketch.png 30 25)" = "210 43 43" ] && [ "$(px $D/sketch.png 70 25)" = "255 255 255" ]'
out=$($S "$D" circle 75 60 10 blue fill); check "C1 whole sketch kept: rect still there after circle" '[ "$(px $D/sketch.png 75 60)" = "31 95 209" ] && [ "$(px $D/sketch.png 30 25)" = "210 43 43" ] && [[ "$out" == *"(2 shapes)" ]]'
out=$($S "$D" line 0 5 99 5 green); check "L1 line is drawn" '[ "$(px $D/sketch.png 50 5)" != "255 255 255" ]'
out=$($S "$D" text 5 60 AB); check "T1 text draws dark pixels (A top row bit at col 1..3)" '[ "$(px $D/sketch.png 7 60)" = "17 17 17" ]'
out=$($S "$D" arrow 5 75 60 75); check "A1 arrow is drawn" '[ "$(px $D/sketch.png 30 75)" != "255 255 255" ]'
out=$($S "$D" undo); check "U1 undo removes the last shape and redraws" '[[ "$out" == *"(4 shapes)" ]] && [ "$(px $D/sketch.png 30 75)" = "255 255 255" ]'
check "V1 svg written with the shapes" 'grep -q "<circle" $D/sketch.svg && grep -q "<rect" $D/sketch.svg && ! grep -q "<path" $D/sketch.svg'
before=$(cat "$D/sketch.json")
for bad in "line 1 2 3" "line a b c d" "circle 1 2 3 nocolor" "rect 1 2 3 4 #zzzzzz" "line 1 2 3 4 red fill" "frob 1" "text 1 2 $(printf 'x%.0s' {1..81})" "line 1 2 3 99999"; do
  # shellcheck disable=SC2086
  $S "$D" $bad >/dev/null 2>&1; rc=$?
  check "B1 bad input exits 2, sketch unchanged: $bad" '[ $rc = 2 ] && [ "$(cat $D/sketch.json)" = "$before" ]'
done
out=$($S "$T/none" show 2>&1); rc=$?; check "B2 show without new: exit 2" '[ $rc = 2 ]'
$S "$T/e" new 10 10 >/dev/null; out=$($S "$T/e" undo 2>&1); rc=$?; check "B3 undo on empty: exit 2" '[ $rc = 2 ]'
out=$($S "$T/big" new 5000 5000 2>&1); rc=$?; check "B4 canvas over 1200: exit 2" '[ $rc = 2 ]'
$S "$T/x" new 10 10 >/dev/null
python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["shapes"]=[{"k":"line","a":[1,1,2,2],"c":"#111111"}]*500; json.dump(d,open(p,"w"))' "$T/x/sketch.json"
out=$($S "$T/x" line 1 1 2 2 2>&1); rc=$?
check "B5 shape cap: 501st shape refused" '[ $rc = 2 ]'
out=$($S "$T/y" new 10 10 >/dev/null; $S "$T/y" text 1 1 'a<b&"c' >/dev/null; cat "$T/y/sketch.svg"); check "X1 svg text is escaped" '[[ "$out" == *"A&lt;B&amp;&quot;C"* ]]'
# --- send (#618): fake gh (upload) + fake secretary (post) ---
cat > "$T/gh" <<'G'
#!/bin/bash
echo "$*" >> "$LOG/gh.log"; cat > "$LOG/gh.in"
[ -n "$GH_FAIL" ] && { echo "boom" >&2; exit 1; }
echo '{"content":{"html_url":"https://github.com/o/priv/blob/main/'"${4#repos/o/priv/contents/}"'"}}'
G
cat > "$T/sec" <<'G'
#!/bin/bash
[ -n "$SEC_FAIL" ] && { echo "nope" >&2; exit 1; }
printf '%s\n' "$*" >> "$LOG/sec.log"
G
chmod +x "$T/gh" "$T/sec"
export LOG=$T/log GH=$T/gh SECRETARY=$T/sec SKETCH_REPO=o/priv REPO=o/board; mkdir -p "$LOG"
$S "$T/s2" new 20 20 >/dev/null; $S "$T/s2" rect 2 2 10 10 red fill >/dev/null
out=$($S "$T/s2" send '#42' 2>&1); rc=$?
check "S1 send exits 0 and says where" '[ $rc = 0 ] && [[ "$out" == "sent images/sketch-"*".png to #42" ]]'
check "S2 exactly one comment posted on #42 holding the image URL" '[ "$(grep -c "^say " $LOG/sec.log)" = 1 ] && [[ "$(cat $LOG/sec.log)" == "say o/board#42 "*"https://github.com/o/priv/blob/main/images/sketch-"*".png?raw=true"* ]]'
check "S3 upload is a PUT to SKETCH_REPO images/ and carries the PNG bytes" '[[ "$(cat $LOG/gh.log)" == "api -X PUT repos/o/priv/contents/images/sketch-"*".png --input -" ]] && [ "$(python3 -I -c "import json,base64,sys; sys.stdout.buffer.write(base64.b64decode(json.load(open(sys.argv[1]))[\"content\"]))" $LOG/gh.in | md5sum)" = "$(md5sum < $T/s2/sketch.png)" ]'
rm -f "$LOG"/*.log
out=$($S "$T/s2" send 7 2>&1); rc=$?; check "S4 plain number works too" '[ $rc = 0 ] && [[ "$(cat $LOG/sec.log)" == "say o/board#7 "* ]]'
rm -f "$LOG"/*.log; rm -f "$T/s2/sketch.png"
out=$($S "$T/s2" send '#42' 2>&1); rc=$?; check "S5 missing PNG: exit 2, nothing uploaded or posted" '[ $rc = 2 ] && [ ! -e $LOG/gh.log ] && [ ! -e $LOG/sec.log ]'
echo "not a png" > "$T/s2/sketch.png"
out=$($S "$T/s2" send '#42' 2>&1); rc=$?; check "S6 non-PNG file: exit 2, nothing sent" '[ $rc = 2 ] && [ ! -e $LOG/gh.log ] && [ ! -e $LOG/sec.log ]'
$S "$T/s2" show >/dev/null
for bad in "" "#0" "#x" "1 2" "#4;ls"; do
  # shellcheck disable=SC2086
  out=$($S "$T/s2" send $bad 2>&1); rc=$?; check "S7 bad issue arg '$bad': exit 2, nothing sent" '[ $rc = 2 ] && [ ! -e $LOG/gh.log ] && [ ! -e $LOG/sec.log ]'
done
out=$(SKETCH_REPO='' HOME=$T/nohome $S "$T/s2" send '#42' 2>&1); rc=$?; check "S8 no SKETCH_REPO: exit 2, nothing sent" '[ $rc = 2 ] && [ ! -e $LOG/gh.log ]'
out=$(GH_FAIL=1 $S "$T/s2" send '#42' 2>&1); rc=$?; check "S9 upload fails: exit 1, nothing posted" '[ $rc = 1 ] && [ ! -e $LOG/sec.log ]'
out=$(SEC_FAIL=1 $S "$T/s2" send '#42' 2>&1); rc=$?; check "S10 post fails: exit 1 and says so" '[ $rc = 1 ] && [[ "$out" == *"post failed"* ]]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
