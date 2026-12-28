#!/bin/bash
# Test master-log takes seq and prev from the real tail (#3626).
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/d MASTER_LOG_JOURNAL=0
unset MASTER_LOG_OFF MASTER_LOG_NOW MASTER_LOG_MAX_BYTES
ML=tools/master-log
L=$T/d/master.jsonl
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
fld() { python3 -I -c 'import json,sys;print(json.loads(sys.argv[1])[sys.argv[2]])' "$1" "$2"; }

# 1 stale state: seq 3 and prev = sha of line 2
$ML add jobs k1 1 s1 m1
cp "$T/d/master.state" "$T/saved"
$ML add jobs k2 1 s2 m2
cp "$T/saved" "$T/d/master.state"
$ML add jobs k3 1 s3 m3
l3=$(sed -n 3p "$L")
h2=$(sed -n 2p "$L" | tr -d '\n' | sha256sum | cut -c1-64)
[ "$(fld "$l3" seq)" = 3 ] && ok "stale state seq 3" || bad "seq $(fld "$l3" seq)"
[ "$(fld "$l3" prev)" = "$h2" ] && ok "prev is sha of line 2" || bad "prev"
$ML verify >/dev/null && ok "verify" || bad "verify failed"

# 2 after rotation: no master.jsonl, tail is .1
rm -rf "$T/d"
MASTER_LOG_MAX_BYTES=10 $ML add jobs k1 1 s1 m1
[ -e "$L" ] && bad "expected rotation" || ok "rotated"
MASTER_LOG_MAX_BYTES=10 $ML add jobs k2 1 s2 m2
last=$(tail -n1 "$T/d/master.jsonl.1" 2>/dev/null)
[ "$(fld "$last" seq)" = 2 ] && ok "rotation seq 2" || bad "rotation seq"

# 3 no state file
rm -rf "$T/d"
$ML add jobs k1 1 s1 m1
$ML add jobs k2 1 s2 m2
rm "$T/d/master.state"
$ML add jobs k3 1 s3 m3
l3=$(sed -n 3p "$L")
h2=$(sed -n 2p "$L" | tr -d '\n' | sha256sum | cut -c1-64)
[ "$(fld "$l3" seq)" = 3 ] && [ "$(fld "$l3" prev)" = "$h2" ] \
  && ok "no state" || bad "no state"

# 4 last line not JSON: state kept, one stderr line
rm -rf "$T/d"
$ML add jobs k1 1 s1 m1
echo garbage >>"$L"
err=$($ML add jobs k2 1 s2 m2 2>&1 >/dev/null)
[ "$(printf '%s\n' "$err" | grep -c .)" = 1 ] && ok "one stderr line" || bad "stderr: $err"
l=$(sed -n 3p "$L")
[ "$(fld "$l" seq)" = 2 ] && ok "state seq kept" || bad "kept seq"

exit $fail
