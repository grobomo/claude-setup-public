#!/bin/bash
# tests/test_config_dir_modes.sh: ~/.config/claude-setup is private (#2915).
# Runs both installers and tools/canary with a temp HOME and umask 022:
# folders must be 700, every file 600.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; FAIL=1; }
mkdir -p "$T/bin" "$T/home"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/systemctl"
cat > "$T/bin/gh" <<'G'
#!/bin/bash
case "$*" in
  "api repos/o/r --jq .private") echo true ;;
  api\ repos/o/r/issues\?labels*) echo 7 ;;
  api\ repos/o/r/issues/7/comments\ -f*) echo 100 ;;
  *) ;;
esac
G
chmod +x "$T/bin/systemctl" "$T/bin/gh"
export HOME=$T/home PATH=$T/bin:$PATH GH_BIN=$T/bin/gh
unset CANARY_CONFIG WEEKLY_REPORT_ENABLE_DIR
umask 022
sh "$HERE/modules/monitoring/review-rcas/install-review-rcas.sh" o/r#1 \
  >/dev/null 2>&1 || no "review-rcas installer failed"
sh "$HERE/modules/claude/weekly-report/install-weekly-report.sh" \
  review-rcas >/dev/null 2>&1 || no "weekly-report installer failed"
"$HERE/tools/canary" setup o/r >/dev/null || no "canary setup failed"
"$HERE/tools/canary" post >/dev/null || no "canary post failed"
C=$HOME/.config/claude-setup
for f in review-rcas.env canary.env canary-last.json weekly-report.d/review-rcas; do
  m=$(stat -c %a "$C/$f" 2>/dev/null)
  [ "$m" = 600 ] && ok "$f is 600" || no "$f is '$m', want 600"
done
for d in "" weekly-report.d; do
  m=$(stat -c %a "$C/$d" 2>/dev/null)
  [ "$m" = 700 ] && ok "dir ${d:-claude-setup} is 700" || no "dir ${d:-claude-setup} is '$m', want 700"
done
# Nothing else in the tree is group/other readable.
bad=$(find "$C" \( -type f -o -type d \) -perm /077 | head -3)
[ -z "$bad" ] && ok "no group/other bits" || no "open: $bad"
# An old 755 folder with a 644 file is tightened on re-run.
chmod 755 "$C" "$C/weekly-report.d"; chmod 644 "$C/canary.env"
"$HERE/tools/canary" setup o/r >/dev/null
[ "$(stat -c %a "$C")" = 700 ] && ok "canary tightens old folder" \
  || no "canary left old folder open"
chmod 755 "$C"
sh "$HERE/modules/claude/weekly-report/install-weekly-report.sh" \
  review-rcas >/dev/null 2>&1
[ "$(stat -c %a "$C" "$C/weekly-report.d" "$C/canary.env" | tr '\n' ' ')" = "700 700 600 " ] \
  && ok "re-run tightens old modes" || no "re-run left old modes"
exit $FAIL
