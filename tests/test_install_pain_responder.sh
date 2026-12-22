#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2119,SC2120  # eval strings in ok
# Test modules/pain/install-pain-responder.sh (#2145) in a ROOT prefix
# with a fake systemctl: unit copied without .draft at 0644, the
# systemctl calls in order, re-run safe, --undo, refusals, and the
# steps file pins match sha256sum of the files.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/pain/install-pain-responder.sh
# .draft until the allowlist has the pain prefix (manager step);
# then renamed to 2145.steps. Q picks whichever exists.
Q=$D/wiki/queue/2145.steps; [ -f "$Q" ] || Q=$Q.draft
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$T" > "$T/sc"; chmod +x "$T/sc"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/r; F=$R/etc/systemd/system/pain-responder.service; mkdir -p "$R"
run() { ROOT=$R SYSTEMCTL=$T/sc sh "$I" "$@"; }
out=$(run 2>&1); rc=$?
ok "install exits 0 ($out)" '[ $rc = 0 ]'
ok "unit is the draft" 'cmp -s "$F" "$D/modules/pain/pain-responder.service.draft"'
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
# Steps file: every gsu-file sha256 matches the file in the repo,
# and the installer itself is pinned and called.
ok "steps file exists" '[ -f "$Q" ]'
n=0
while read -r w src _dest sum; do
  [ "$w" = gsu-file ] || continue; n=$((n+1))
  got=$(sha256sum "$D/$src" | cut -d" " -f1)
  ok "pin $src" '[ "$got" = "$sum" ]'
done < "$Q"
ok "pins found ($n)" '[ "$n" -gt 0 ]'
P=/opt/claude-setup/modules/pain
ok "installer pinned" 'grep -q "^gsu-file modules/pain/install-pain-responder.sh $P/install-pain-responder.sh " "$Q"'
ok "installer called" 'grep -qx "$P/install-pain-responder.sh" "$Q"'
ok "header has Check and Undo" 'head -2 "$Q" | grep -q "Check:" && head -2 "$Q" | grep -q "Undo:"'
if command -v shellcheck >/dev/null; then
  ok "shellcheck installer" 'shellcheck "$I"'
fi
if [ $fails = 0 ]; then echo "PASS: test_install_pain_responder"; else echo "FAILED: $fails"; exit 1; fi
