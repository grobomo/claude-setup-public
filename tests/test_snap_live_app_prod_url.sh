#!/usr/bin/env bash
# #1435: snap-live-app picks SNAP_URL > PROD_URL > comms-app.env default.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
H=$(mktemp -d); trap 'rm -rf "$H"' EXIT INT TERM
export HOME=$H
pass=0; fail=0
url() { env "$@" python3 -I -c '
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("snap", sys.argv[1]); s = u.spec_from_loader("snap", l)
mod = u.module_from_spec(s); l.exec_module(mod)
print(mod.pick_url())' "$ROOT/tools/snap-live-app"; }
ck() { if [ "$2" = "$3" ]; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1: got $2"; fail=$((fail+1)); fi; }
d=$(url -u SNAP_URL -u PROD_URL X=1)
ck "default is the local URL" "${d%%:*}" http
ck "PROD_URL used" "$(url -u SNAP_URL PROD_URL=http://127.0.0.1:9/)" http://127.0.0.1:9/
ck "SNAP_URL beats PROD_URL" "$(url SNAP_URL=http://a/ PROD_URL=http://b/)" http://a/
ck "unset PROD_URL = default" "$(url -u SNAP_URL -u PROD_URL X=1)" "$d"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
