#!/bin/sh
# Tests for tools/check-file-modes (#205). Temp dirs only.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
C="python3 -I $D/tools/check-file-modes"
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
new() {
  rm -rf "$T/h"; mkdir -p "$T/h/c/sub" "$T/h/r"
  chmod 700 "$T/h" "$T/h/c" "$T/h/c/sub"
  echo x > "$T/h/c/x.env"; chmod 600 "$T/h/c/x.env"
  echo x > "$T/h/r/f"; chmod 644 "$T/h/r/f"
}
run() { $C --home "$T/h" --config "$T/h/c" --repo "$T/h/r" "$@"; }

new; out=$(run); rc=$?
[ $rc = 0 ] && [ -z "$out" ] && ok "clean -> 0" || no "clean ($rc)"

new; chmod 644 "$T/h/c/x.env"; out=$(run); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q "chmod 600 '$T/h/c/x.env'" \
  && ok "644 env -> 1 + chmod" || no "644 env ($rc: $out)"

# other-only bits: no group bit to hide
new; chmod 604 "$T/h/c/x.env"; out=$(run); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q "chmod 600 '$T/h/c/x.env'" \
  && ok "604 env -> 1" || no "604 env ($rc: $out)"

new; chmod 755 "$T/h/c/sub"; out=$(run); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q "chmod 700 '$T/h/c/sub'" \
  && ok "755 subdir -> 700" || no "755 subdir ($rc: $out)"

new; chmod 755 "$T/h"; out=$(run); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q "chmod 700 '$T/h'" \
  && ok "home 755 -> 700" || no "home 755 ($rc: $out)"

new; chmod 666 "$T/h/r/f"; out=$(run); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q "chmod 664 '$T/h/r/f'" \
  && ok "world-writable repo file" || no "repo o+w ($rc: $out)"

new; chmod 640 "$T/h/c/x.env"; run --fix >/dev/null 2>&1; rc=$?
m=$(stat -c %a "$T/h/c/x.env")
[ $rc = 0 ] && [ "$m" = 600 ] && ok "--fix sets 600" \
  || no "--fix ($rc, mode $m)"

new; ln -s /etc/passwd "$T/h/c/link"; out=$(run); rc=$?
[ $rc = 0 ] && ok "symlink ignored" || no "symlink ($rc: $out)"

$C --bogus >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad arg -> 2" || no "bad arg ($rc)"
exit $fail
