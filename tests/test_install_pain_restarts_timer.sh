#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use these vars
# Test modules/pain/install-pain-restarts-timer.sh (#2170) with a
# temp HOME and a fake systemctl: units land 0644, a second run
# copies nothing, symlinked targets are refused, the units verify.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/pain/install-pain-restarts-timer.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$T" > "$T/sc"
chmod +x "$T/sc"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
H=$T/home; mkdir -p "$H"; U=$H/.config/systemd/user
run() { HOME=$1 SYSTEMCTL=$T/sc bash "$I"; }
out=$(run "$H" 2>&1); rc=$?
ok "first run exits 0 ($out)" '[ $rc = 0 ]'
for u in pain-restarts.service pain-restarts.timer; do
  ok "$u same as draft" 'cmp -s "$D/modules/pain/$u.draft" "$U/$u"'
  ok "$u mode 0644" '[ "$(stat -c %a "$U/$u")" = 644 ]'
done
ok "daemon-reload" 'grep -qx -- "--user daemon-reload" "$T/sc.log"'
ok "timer enabled now" 'grep -qx -- "--user enable --now pain-restarts.timer" "$T/sc.log"'
m1=$(stat -c %Y.%i "$U"/pain-restarts.*); : > "$T/sc.log"
out=$(run "$H" 2>&1); rc=$?
ok "second run exits 0" '[ $rc = 0 ]'
ok "second run copies nothing" '[ "$(stat -c %Y.%i "$U"/pain-restarts.*)" = "$m1" ] && ! printf "%s" "$out" | grep -q installed:'
ok "second run no reload" '! grep -q daemon-reload "$T/sc.log"'
# Draft unit: four ExecStart lines in order, "-" on the three new ones,
# a timeout and the env vars (#2303).
S=${PAIN_SERVICE_DRAFT:-$D/modules/pain/pain-restarts.service.draft}
ex=$(grep '^ExecStart=' "$S")
ok "four ExecStart lines" '[ "$(printf "%s\n" "$ex" | wc -l)" = 4 ]'
ok "ExecStart order" '[ "$(printf "%s\n" "$ex" | sed -n 1p | grep -c apply_restarts.py)" = 1 ] && printf "%s\n" "$ex" | sed -n 2p | grep -q "^ExecStart=-.*tools/fill-pain-inputs$" && printf "%s\n" "$ex" | sed -n 3p | grep -q "^ExecStart=-.*tools/run-pain-detectors$"'
ok "ExecStart 4 is write-pain-readings (#3054)" 'printf "%s\n" "$ex" | sed -n 4p | grep -q "^ExecStart=-.*tools/write-pain-readings$"'
ok "apply_restarts has no - prefix" 'printf "%s\n" "$ex" | sed -n 1p | grep -q "^ExecStart=/usr/bin/python3"'
ok "TimeoutStartSec set" 'grep -Eq "^TimeoutStartSec=[0-9]+" "$S"'
for v in PAIN_INPUTS_DIR PAIN_OUTBOX_DIR PAIN_GH_TIMEOUT; do
  ok "env $v" 'grep -q "^Environment=$v=" "$S"'
done
# Missing dirs are reported; present dirs are said ok.
out=$(HOME=$H PAIN_INPUTS_DIR=$T/nope PAIN_OUTBOX_DIR=$T/nope/o SYSTEMCTL=$T/sc bash "$I" 2>&1)
ok "missing dirs reported" 'printf "%s" "$out" | grep -q "missing dir: $T/nope" && printf "%s" "$out" | grep -q "missing dir: $T/nope/o"'
mkdir -p "$T/in/outbox"
out=$(HOME=$H PAIN_INPUTS_DIR=$T/in PAIN_OUTBOX_DIR=$T/in/outbox SYSTEMCTL=$T/sc bash "$I" 2>&1)
ok "present dirs ok" 'printf "%s" "$out" | grep -q "dir ok: $T/in" && ! printf "%s" "$out" | grep -q "missing dir"'
# Symlinked unit file: refused, target untouched.
V=$T/victim; echo keep > "$V"
rm "$U/pain-restarts.timer"; ln -s "$V" "$U/pain-restarts.timer"
ok "symlinked unit refused" '! run "$H" >/dev/null 2>&1'
ok "symlink target untouched" '[ "$(cat "$V")" = keep ]'
# Symlinked unit dir: refused, nothing written there.
H2=$T/h2; mkdir -p "$H2/.config/systemd" "$T/elsewhere"
ln -s "$T/elsewhere" "$H2/.config/systemd/user"
ok "symlinked unit dir refused" '! run "$H2" >/dev/null 2>&1 && [ -z "$(ls -A "$T/elsewhere")" ]'
# Units verify (as copies with the real names; only lines about them
# count, verify also warns on unrelated host units).
if command -v systemd-analyze >/dev/null; then
  C=$T/v; mkdir -p "$C"
  for u in pain-restarts.service pain-restarts.timer; do cp "$D/modules/pain/$u.draft" "$C/$u"; done
  mkdir -p "$T/xdg"; v=$(XDG_RUNTIME_DIR=$T/xdg systemd-analyze verify --user "$C/pain-restarts.service" "$C/pain-restarts.timer" 2>&1 | grep pain-restarts)
  ok "systemd-analyze verify clean ($v)" '[ -z "$v" ]'
else
  echo "skip: no systemd-analyze"
fi
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; exit 1; fi
