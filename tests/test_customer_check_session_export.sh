#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4564: the boxes of wiki/howto/customer-check-session-export.md, run in
# order on a real export (survey on the fake console, as in
# test_console_export.sh): the good file passes (sha256 equals the
# `export ok` value, SHA256SUMS check ok, action lines print); a copy
# with one changed byte inside fails the SHA256SUMS box and a copy with a
# changed archive byte fails the sha256 compare. F is a path in a
# downloads subfolder (step 3 uses its base name); boxes under ci-skip
# are not run. PAGE overrides the page.
# Usage: bash tests/test_customer_check_session_export.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-check-session-export.md}
T=${KEEP:-$(mktemp -d)}; [ -n "${KEEP:-}" ] || trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# the boxes, in page order: $T/box1 ... boxN; a box right after a
# `<!-- ci-skip ... -->` line is not run (it needs a phone app, #4612)
awk -v t="$T" '/^<!-- ci-skip/ {sk=1; next} /^```/ {if (b) {close(f)} else if (sk) {f="/dev/null"} else {n++; f=t "/box" n}; if (b) sk=0; b=!b; next} b {print > f}' "$PAGE"
nbox=$(ls "$T"/box* 2>/dev/null | wc -l)
[ "$nbox" = 5 ] && ok "page has 5 unskipped boxes" || bad "page has $nbox unskipped boxes, want 5"
[ "$(grep -c '^<!-- ci-skip' "$PAGE")" = 2 ] && ok "2 boxes under ci-skip" || bad "ci-skip count"
grep -q 'sha256sum -c SHA256SUMS' "$T"/box* 2>/dev/null &&
  ok "a box runs the SHA256SUMS check" || bad "no SHA256SUMS check box"

python3 -I - "$D" "$T" <<'PY' || bad "export setup"
import os, subprocess, sys
D, T = sys.argv[1], sys.argv[2]
M = os.path.join(D, "modules", "console-runner")
sys.path.insert(0, M)
from fake_console import FakeConsole
line = subprocess.run([os.path.join(D, "tools", "render-consent"),
                       "no-billing"], capture_output=True,
                      text=True).stdout.strip().splitlines()[-1]
c = FakeConsole()
try:
    S = os.path.join(T, "s")
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "run_survey.py"),
         "--driver", "fake", "--provider",
         os.path.join(M, "providers", "fake-console.json"),
         "--profile", "no-billing", "--accepted", line,
         "--server-id", "srv-1", "--ip", "203.0.113.10",
         "--hostname", "web1.example.test", "--base", c.base,
         "--render-consent", os.path.join(D, "tools", "render-consent"),
         "--sink-file", os.path.join(T, "sink"), "--out", S],
        capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    os.makedirs(os.path.join(T, "dl"))
    r = subprocess.run(
        [sys.executable, "-I", os.path.join(M, "export_session.py"),
         "--session", S, "--out", os.path.join(T, "dl", "survey.tar.gz")],
        capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    open(os.path.join(T, "value"), "w").write(
        r.stdout.splitlines()[-1].split()[-1])
finally:
    c.close()
PY
[ -s "$T/value" ] || { echo "failures: $((fails + 1))"; exit 1; }
want=$(cat "$T/value")

# (steps 4 and 5 use the D the page sets in box 3)
# run the boxes 1..5 in order in $1 on file $2; output in $1/out
run_boxes() {
  mkdir -p "$1/w"
  mkdir -p "$1/w/downloads"
  cp "$2" "$1/w/downloads/survey.tar.gz"
  for i in 1 2 3 4 5; do
    printf 'F=downloads/survey.tar.gz\n' > "$1/script$i"
    [ "$i" -ge 3 ] && grep '^D=' "$T/box3" >> "$1/script$i"
    cat "$T/box$i" >> "$1/script$i"
  done
  (cd "$1/w" && for i in 1 2 3 4 5; do
     bash "$1/script$i" > "$1/o$i" 2>&1; echo $? > "$1/rc$i"
   done)
}

G="$T/good"; mkdir "$G"
run_boxes "$G" "$T/dl/survey.tar.gz"
for i in 1 2 3 4 5; do
  [ "$(cat "$G/rc$i")" = 0 ] && ok "good: box $i exit 0" || bad "good: box $i exit $(cat "$G/rc$i")"
done
[ "$(awk '{print $1}' "$G/o2")" = "$want" ] && ok "good: sha256 equals export ok value" || bad "good: sha256 differs"
grep -q 'OK$' "$G/o4" && ! grep -q FAILED "$G/o4" && ok "good: every file OK" || bad "good: SHA256SUMS check"
grep -q '"action"' "$G/o5" && ok "good: action lines shown" || bad "good: no action lines"

# one changed byte in a shot, archive rebuilt: sha256 differs AND -c fails
B="$T/bad1"; mkdir -p "$B/x"
tar -xzf "$T/dl/survey.tar.gz" -C "$B/x"
sh=$(ls "$B/x/shots" | head -1)
printf 'X' | dd of="$B/x/shots/$sh" bs=1 count=1 conv=notrunc 2>/dev/null
(cd "$B/x" && tar -czf "$B/survey.tar.gz" SHA256SUMS actions.jsonl shots)
run_boxes "$B" "$B/survey.tar.gz"
[ "$(awk '{print $1}' "$B/o2")" != "$want" ] && ok "changed byte: sha256 differs from value" || bad "changed byte: same sha256"
grep -q FAILED "$B/o4" && ok "changed byte: SHA256SUMS box fails" || bad "changed byte: SHA256SUMS box passed"

# the page's own extra rules: ASCII, 38 columns, Check/Undo per step
long=$(awk '/^```/ {b=!b; next} b && length($0) > 38 {print}' "$PAGE")
[ -z "$long" ] && ok "box lines <= 38 columns" || bad "box line over 38 columns"
bs=$(awk '/^```/ {b=!b; next} b && /\\$/ {print}' "$PAGE")
[ -z "$bs" ] && ok "no box line ends in a backslash" || bad "box line ends in a backslash"
LC_ALL=C grep -qP '[^\x00-\x7F]' "$PAGE" && bad "non-ASCII byte" || ok "ASCII only"
steps=$(grep -c '^### [0-9]' "$PAGE")
[ "$(grep -c '^Check: ' "$PAGE")" = "$steps" ] && [ "$(grep -c '^Undo: ' "$PAGE")" = "$steps" ] &&
  ok "a Check: and an Undo: per step" || bad "Check:/Undo: count"
grep -q 'customer-check-session-export.md' "$D/wiki/howto/assisted-console-run.md" &&
  ok "step 11 names the page" || bad "step 11 does not name the page"
echo "failures: $fails"
[ "$fails" = 0 ]
