#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2119,SC2120  # eval strings in ok
# Test modules/pain/install-pain-responder.sh (#2145) in a ROOT prefix
# with a fake systemctl: unit copied without .draft at 0644, the
# systemctl calls in order, re-run safe, --undo, refusals. It does not
# read the card's steps file (#2214: only tests/test_queue_N_steps.sh
# may, so retiring a steps file retires its test with it).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/pain/install-pain-responder.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$T" > "$T/sc"; chmod +x "$T/sc"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/r; F=$R/etc/systemd/system/pain-responder.service; mkdir -p "$R"
run() { ROOT=$R SYSTEMCTL=$T/sc sh "$I" "$@"; }
out=$(run 2>&1); rc=$?
ok "install exits 0 ($out)" '[ $rc = 0 ]'
ok "unit is the draft" 'cmp -s "$F" "$D/modules/pain/pain-responder.service.draft"'
DF=$F.d/10-config-exit.conf
ok "drop-in installed (#2213)" 'cmp -s "$DF" "$D/modules/pain/pain-responder-config-exit.conf"'
ok "drop-in 0644" '[ "$(stat -c %a "$DF")" = 644 ]'
ok "unit 0644" '[ "$(stat -c %a "$F")" = 644 ]'
ok "no temp file left" '[ ! -e "$F.tmp" ]'
want=$(printf 'daemon-reload\nenable pain-responder.service\nrestart pain-responder.service')
ok "systemctl calls in order" '[ "$(cat "$T/sc.log")" = "$want" ]'
: > "$T/sc.log"
ok "re-run exits 0" 'run >/dev/null 2>&1'
ok "re-run same calls" '[ "$(cat "$T/sc.log")" = "$want" ]'
: > "$T/sc.log"
ok "undo exits 0" 'run --undo >/dev/null 2>&1'
ok "undo removed unit" '[ ! -e "$F" ]'
ok "undo removed drop-in dir" '[ ! -e "$F.d" ]'
uw=$(printf 'disable --now pain-responder.service\ndaemon-reload')
ok "undo calls" '[ "$(cat "$T/sc.log")" = "$uw" ]'
: > "$T/sc.log"
ok "undo again exits 0" 'run --undo >/dev/null 2>&1'
ok "undo again no disable" '! grep -q disable "$T/sc.log"'
ok "bad arg refused" '! run --nope >/dev/null 2>&1'
ok "not root, no ROOT: refused" '! SYSTEMCTL=$T/sc sh "$I" >/dev/null 2>&1'
# Missing draft: refused, nothing installed.
mkdir -p "$T/lone"; cp "$I" "$T/lone/"
ok "missing draft refused" '! ROOT=$R SYSTEMCTL=$T/sc sh "$T/lone/install-pain-responder.sh" >/dev/null 2>&1 && [ ! -e "$F" ]'
if command -v shellcheck >/dev/null; then
  ok "shellcheck installer" 'shellcheck "$I"'
fi
if [ $fails = 0 ]; then echo "PASS: test_install_pain_responder"; else echo "FAILED: $fails"; exit 1; fi
