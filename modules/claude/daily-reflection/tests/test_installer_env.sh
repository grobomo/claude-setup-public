#!/bin/sh
# #1084: the installer keeps other env lines (SIGNALS_ISSUE) on re-run.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
F=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; F=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/home"
cat > "$T/bin/gh" <<'G'
#!/bin/sh
if [ "$1 $2" = "issue list" ]; then echo 42; fi
exit 0
G
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemctl"
chmod +x "$T/bin/gh" "$T/bin/systemctl"
E=$T/home/.config/claude-setup/daily-reflection.env
run() { HOME=$T/home PATH=$T/bin:$PATH sh "$D/install-daily-reflection.sh" o/r >/dev/null; }
run
[ "$(cat "$E")" = "REFLECTION_REPO=o/r
REFLECTION_ISSUE=o/r#42" ] && ok "fresh install writes two keys" || bad "fresh content"
[ "$(stat -c %a "$E")" = 600 ] && ok "mode 600" || bad "mode"
printf 'REFLECTION_ISSUE=old#1\nSIGNALS_ISSUE=o/r#7\nREFLECTION_REPO=old\n' > "$E"
chmod 644 "$E"
run
grep -qx 'SIGNALS_ISSUE=o/r#7' "$E" && ok "SIGNALS_ISSUE kept" || bad "SIGNALS_ISSUE lost"
grep -qx 'REFLECTION_ISSUE=o/r#42' "$E" && grep -qx 'REFLECTION_REPO=o/r' "$E" \
  && [ "$(wc -l < "$E")" -eq 3 ] && ok "keys updated in place" || bad "keys not updated"
[ "$(stat -c %a "$E")" = 600 ] && ok "mode 600 after re-run" || bad "mode after re-run"
[ "$(find "$T/home/.config/claude-setup" -mindepth 1 -maxdepth 1 ! -name weekly-report.d | wc -l)" -eq 1 ] && ok "no temp left" || bad "temp left"
U=$T/home/.config/systemd/user
grep -q '04:00:00 America/Chicago' "$U/friction-record.timer" \
  && grep -q "^ExecStart=.*/modules/claude/daily-reflection/friction_trend.py" "$U/friction-record.service" \
  && ok "friction-record timer and unit (#2230)" || bad "friction-record unit missing"
exit $F
