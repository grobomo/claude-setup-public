#!/usr/bin/env bash
# Tests install-pain-heldout-inbox.sh under --root and --dry-run
# (#3224, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
D=${1:-modules/pain/heldout}
S=$D/install-pain-heldout-inbox.sh
SRC=$D/pain-heldout.tmpfiles.conf
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
bad() { echo "FAIL: $1"; fail=1; }
DST=$T/etc/tmpfiles.d/pain-heldout.tmpfiles.conf
sh "$S" --root "$T" --dry-run >"$T/o1" 2>&1 || bad "first run exit $?"
cmp -s "$SRC" "$DST" || bad "installed file differs from repo file"
[ "$(stat -c %a "$DST" 2>/dev/null)" = 644 ] || bad "mode not 644"
grep -q 'skipped: systemd-tmpfiles' "$T/o1" || bad "tmpfiles not skipped"
# The tmpfiles line: type d, path, mode 0750, owner root, group pain-scorer.
L=$(grep -v -e '^#' -e '^$' "$SRC")
[ "$(printf '%s\n' "$L" | wc -l)" = 1 ] || bad "want exactly one tmpfiles line"
[ "$L" = "d /var/lib/pain-heldout-inbox 0750 root pain-scorer -" ] ||
  bad "tmpfiles line wrong: $L"
# Second run changes nothing.
i1=$(stat -c '%i %Y' "$DST")
sleep 1
sh "$S" --root "$T" --dry-run >"$T/o2" 2>&1 || bad "second run exit $?"
[ "$(stat -c '%i %Y' "$DST")" = "$i1" ] || bad "second run changed the file"
grep -q '^unchanged' "$T/o2" || bad "second run not 'unchanged'"
# Without --root a normal user is refused.
if [ "$(id -u)" != 0 ]; then
  sh "$S" >/dev/null 2>&1 && bad "ran without root or --root"
fi
sh "$S" --bogus >/dev/null 2>&1 && bad "bad option accepted"
[ "$fail" = 0 ] && echo "PASS: install-pain-heldout-inbox"
exit "$fail"
