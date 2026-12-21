#!/bin/sh
# #1346: the installer copies both unit files, enables the timer,
# writes the optional env file, and refuses root-less failures.
# Fake HOME and a fake systemctl; nothing real is touched.
set -eu
M=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home"
cat > "$T/bin/systemctl" <<'F'
#!/bin/sh
echo "$*" >> "$FAKE_LOG"
[ "${FAKE_FAIL:-}" = enable ] && case "$*" in *enable*) exit 1;; esac
exit 0
F
chmod +x "$T/bin/systemctl"
export HOME="$T/home" FAKE_LOG="$T/log" PATH="$T/bin:$PATH"
fail() { echo "FAIL: $1"; exit 1; }

sh "$M/install-review-rcas.sh" o/r#5 >/dev/null || fail "install exited non-zero"
U=$HOME/.config/systemd/user
[ -f "$U/weekly-report.service" ] || fail "service not copied"
[ -f "$U/weekly-report.timer" ] || fail "timer not copied"
[ -e "$HOME/.config/claude-setup/weekly-report.d/review-rcas" ] || fail "job not on"
grep -q 'enable --now weekly-report.timer' "$FAKE_LOG" || fail "timer not enabled"
grep -q 'daemon-reload' "$FAKE_LOG" || fail "no daemon-reload"
grep -qx 'REVIEW_ISSUE=o/r#5' "$HOME/.config/claude-setup/review-rcas.env" \
  || fail "env file missing"
sh "$M/install-review-rcas.sh" >/dev/null || fail "re-run failed"
FAKE_FAIL=enable sh "$M/install-review-rcas.sh" >/dev/null 2>&1 \
  && fail "enable failure not reported"
echo "ok: install-review-rcas"
