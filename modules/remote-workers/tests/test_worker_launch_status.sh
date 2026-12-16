#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Non-root test of worker-launch status() (#717): the answer carries
# the newest STATE/status/*.json text. Imports the module, points STATE
# at a temp dir. L=path overrides the file (mutation checks).
L=${L:-$(cd "$(dirname "$0")/.." && pwd)/worker-launch}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/status"
status() { python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
wl.STATE = sys.argv[2]; wl.cards = lambda: []
wl.status()' "$L" "$T"; }
F=0
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; F=1; fi; }
o=$(status)
ck "S1 no status files: status null" '[[ $o == *"\"status\": null"* ]]'
printf '{"name":"w","time":1,"text":"old"}' >"$T/status/a.json"; touch -d '2 hours ago' "$T/status/a.json"
printf '{"name":"w","time":2,"text":"new"}' >"$T/status/b.json"
o=$(status)
ck "S2 newest status file returned" '[[ $o == *new* && $o != *old* ]]'
exit $F
