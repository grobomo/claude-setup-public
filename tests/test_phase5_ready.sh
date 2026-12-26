#!/bin/bash
# #1984: tools/phase5-ready, one case per check. S=path overrides the
# script (mutation checks). Real hub stub, fake cutover and systemctl.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/phase5-ready"}
T=$(mktemp -d); P=0; F=0
trap 'kill $HP 2>/dev/null; rm -rf "$T"' EXIT
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
python3 -I "$D/modules/hub/stub/hub-stub.py" --socket "$T/hub.sock" &
HP=$!
for _ in $(seq 50); do [ -S "$T/hub.sock" ] && break; sleep 0.1; done
printf '#!/bin/bash\n[ -e %s/cut-bad ] && exit 3\necho old\n' "$T" >"$T/cutover"
printf '#!/bin/bash\n[ -e %s/down-$2 ] && { echo inactive; exit 3; }\necho active\n' "$T" >"$T/systemctl"
chmod +x "$T/cutover" "$T/systemctl"
NOW=1000000
mkdir -p "$T/root"
(cd "$D" && for p in $(grep -oE '"(modules|tools)/[^"]+"' "$S" | tr -d '"'); do
  mkdir -p "$T/root/$(dirname "$p")"; : >"$T/root/$p"; done)
setup() { rm -f "$T"/cut-bad "$T"/down-*; echo "{\"written_at\": $((NOW-60))}" >"$T/mirror.json"; }
# shellcheck disable=SC2034  # RC is read inside chk eval strings
run() { OUT=$(HUB_AGENT_TOKEN=phase5-ready HUB_SOCKET=$T/hub.sock HUB_MIRROR=$T/mirror.json PHASE5_CUTOVER=$T/cutover \
  PHASE5_SYSTEMCTL=$T/systemctl PHASE5_ROOT=$T/root PHASE5_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
setup
for pr in replies review builds; do
  run $pr
  chk "$pr all ok: exit 0" '[ $RC = 0 ] && ! has missing && has "ok hub-socket"'
done
setup; run replies; chk "clock-mirror ok line" 'has "ok clock-mirror"'
setup; mv "$T/hub.sock" "$T/x"; rm -f "$T/x"
run review; chk "hub down: own missing line, exit 1" '[ $RC = 1 ] && has "missing hub-socket:"'
kill $HP; wait $HP 2>/dev/null
python3 -I "$D/modules/hub/stub/hub-stub.py" --socket "$T/hub.sock" & HP=$!
for _ in $(seq 50); do [ -S "$T/hub.sock" ] && break; sleep 0.1; done
setup; touch "$T/cut-bad"; run builds
chk "cutover get fails" '[ $RC = 1 ] && has "missing cutover-get:"'
setup; rm "$T/root/modules/runner/limiter.py"; run builds
chk "part missing" '[ $RC = 1 ] && has "missing part modules/runner/limiter.py:"'
setup; touch "$T/down-pain-responder.service"; run replies
chk "unit inactive" '[ $RC = 1 ] && has "missing unit pain-responder.service:"'
setup; touch "$T/down-runner.timer"; run replies
chk "runner.timer inactive (LZ)" '[ $RC = 1 ] && has "missing unit runner.timer:"'
setup; run replies; chk "runner.timer ok line (LZ)" '[ $RC = 0 ] && has "ok unit runner.timer"'
setup; echo "{\"written_at\": $((NOW-1300))}" >"$T/mirror.json"; run replies
chk "mirror stale" '[ $RC = 1 ] && has "missing clock-mirror: $T/mirror.json written 21 min"'
setup; rm "$T/mirror.json"; run replies
chk "mirror absent" '[ $RC = 1 ] && has "missing clock-mirror: unreadable"'
setup; run nope; chk "bad pair: exit 2" '[ $RC = 2 ]'
setup; run replies; chk "ok line names the path" 'has "ok clock-mirror ($T/mirror.json)"'
# HUB_MIRROR unset: default path (test override), named in both lines
runu() { OUT=$(env -u HUB_MIRROR PHASE5_MIRROR_DEFAULT=$T/dflt.json HUB_AGENT_TOKEN=x HUB_SOCKET=$T/hub.sock \
  PHASE5_CUTOVER=$T/cutover PHASE5_SYSTEMCTL=$T/systemctl PHASE5_ROOT=$T/root PHASE5_NOW=$NOW python3 "$S" replies 2>&1); }
rm -f "$T/dflt.json"; runu
chk "unset mirror: default path in fail line" 'has "clock-mirror: unreadable $T/dflt.json"'
echo "{\"written_at\": $((NOW-60))}" >"$T/dflt.json"; runu
chk "unset mirror: default path in ok line" 'has "ok clock-mirror ($T/dflt.json)"'
# group listed for this account but not in the process groups
GT=$(S=$S python3 -I - <<'PY'
import grp, importlib.machinery as m, importlib.util as u, os, pwd, types, sys
l = m.SourceFileLoader("p5", os.environ["S"]); sp = u.spec_from_loader("p5", l)
p5 = u.module_from_spec(sp); l.exec_module(p5)
me = pwd.getpwuid(os.getuid()).pw_name
fake = types.SimpleNamespace(gr_name="hubgrp", gr_mem=[me])
p5.grp = types.SimpleNamespace(getgrgid=lambda g: fake)
p5.os.getgroups = lambda: []
print(p5.group_hint("/tmp/x.sock"))
fake.gr_mem = []
print(p5.group_hint("/tmp/x.sock"))
p5.os.getgroups = lambda: [os.stat("/tmp").st_gid]
fake.gr_mem = [me]
print(p5.group_hint("/tmp/x.sock"))
PY
)
OUT=$GT
chk "group added not active: restart hint" 'has "group hubgrp added but not active here: restart user@$(id -u)"'
chk "hint absent when not listed or active" '[ "$(grep -c None <<<"$GT")" = 2 ]'
echo "$P passed, $F failed"; [ $F = 0 ]
