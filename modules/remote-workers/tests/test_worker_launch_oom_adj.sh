#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # note is read in eval'd checks; py runs via bash -c
# #814: worker-launch starts claude through `choom -n 600 --`
# (ROUTE_OOM_ADJ). Non-root: imports the module and runs the
# script it builds with fake choom/timeout/claude on PATH.
# L=path overrides the file (mutation checks).
L=${L:-$(cd "$(dirname "$0")/.." && pwd)/worker-launch}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/bin" "$T/nochoom" "$T/home/claude-setup-public"
cat > "$T/bin/choom" <<G
#!/bin/bash
echo "\$*" >> "$T/choom.log"
shift 3
exec "\$@"
G
cat > "$T/bin/timeout" <<'G'
#!/bin/bash
shift 3
exec "$@"
G
cat > "$T/bin/claude" <<G
#!/bin/bash
echo started >> "$T/claude.log"
G
chmod +x "$T"/bin/*
ln -s "$(command -v bash)" "$T/nochoom/bash"
ln -s "$T/bin/timeout" "$T/bin/claude" "$T/nochoom/"
F=0
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; echo "      out: $out"; F=1; fi; }
# py: line 1 "adj|note", then the script, as the module builds them
py() { python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
adj, note = wl.oom_adj()
print(adj + "|" + note.strip()); print(wl.run_script(adj))' "$L"; }
# go PATH [ROUTE_OOM_ADJ=..]: build the script, run it with PATH
go() { local p=$1; shift; rm -f "$T"/*.log
  local spec; spec=$(env -u ROUTE_OOM_ADJ "$@" bash -c "$(declare -f py); L=$L; py")
  note=$(sed -n 1p <<<"$spec"); script=$(sed -n '2,$p' <<<"$spec")
  out=$(HOME=$T/home PATH=$p bash -c "$script" 2>&1)
  for _ in 1 2 3 4 5; do [ -s "$T/claude.log" ] && break; sleep 0.1; done; }
go "$T/bin:$PATH"
ck "T1 default: choom -n 600 -- timeout .. claude" 'grep -q "^-n 600 -- timeout .* claude " "$T/choom.log" && [ -s "$T/claude.log" ]'
go "$T/bin:$PATH" ROUTE_OOM_ADJ=0
ck "T2 =0: no choom, claude starts" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ]'
go "$T/bin:$PATH" ROUTE_OOM_ADJ=
ck "T3 empty: no choom, claude starts" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ]'
go "$T/bin:$PATH" ROUTE_OOM_ADJ=300
ck "T4 value 300 is passed" 'grep -q "^-n 300 --" "$T/choom.log"'
go "$T/bin:$PATH" ROUTE_OOM_ADJ=abc
ck "T5 junk: no choom, claude starts, note for CARD.err" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ] && [[ $note == *"not 0..1000"* ]]'
go "$T/bin:$PATH" ROUTE_OOM_ADJ=1001
ck "T6 1001: off, note" '[ ! -e "$T/choom.log" ] && [[ $note == *"not 0..1000"* ]]'
go "$T/nochoom"
ck "T7 choom missing: claude starts, one line on stderr" '[ ! -e "$T/choom.log" ] && [ -s "$T/claude.log" ] && [[ $out == *"choom missing"* ]]'
exit $F
