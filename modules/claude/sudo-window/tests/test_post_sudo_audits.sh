#!/usr/bin/env bash
# Tests for post-sudo-audits-to-github.sh with a fake gh (no network,
# no root). Usage: bash tests/test_post_sudo_audits.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/post-sudo-audits-to-github.sh}
T=$(mktemp -d)
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CONFIG=$T/sudo-window.env PATH="$T/bin:$PATH" ROOT_LOG=$T/rootlog
AD=$STATE_DIR/sudo-audits
mkdir -p "$AD" "$T/bin"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }

# Fake gh: logs every call (one line, args joined by |), stores bodies,
# prints an issue URL on "issue create". FAKE_GH_FAIL=1: fails.
# FAKE_GH_FAIL_COMMENT=1: only "issue comment" fails.
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ "${FAKE_GH_FAIL:-}" = 1 ] && { echo "fake gh: network down" >&2; exit 1; }
[ "${FAKE_GH_FAIL_COMMENT:-}" = 1 ] && [ "$1 $2" = "issue comment" ] && exit 1
L=$(dirname "$0")/../gh.log
( IFS='|'; echo "$*" ) >> "$L"
prev=""
for a in "$@"; do
  [ "$prev" = --body-file ] && cat "$a" >> "$(dirname "$0")/../bodies"
  prev=$a
done
if [ "$1 $2" = "issue create" ]; then
  n=$(grep -c '^issue|create' "$L"); echo "https://github.com/OWNER/REPO/issues/$n"
fi
exit 0
STUB
chmod +x "$T/bin/gh"
calls() { grep -c "^issue|$1" "$T/gh.log" 2>/dev/null || echo 0; }

audit() {  # audit TS NCMDS UNPLANNED(0/1) [noplan]
  {
    echo "# gsu run audit ($1, closed: timer)"; echo
    echo "## Commands run with sudo ($2)"; echo "    /sbin/sshd -T"; echo
    if [ "$3" = 1 ]; then echo "## NOT IN THE PLAN"; echo "    true"
    else echo "## All commands were in the plan"; fi
    echo; echo "## Files changed under /etc during the window"; echo "    /etc/ssh"
    if [ "${4:-}" != noplan ]; then
      echo; echo "## Plan as granted"; echo; echo "# Sudo plan: test $1"; echo '$ sudo sshd -T'
    fi
  } > "$AD/$1.md"
}
audit 20261206-234110 5 1
audit 20261207-101500 2 0

out=$(sh "$S" 2>&1); rc=$?
check "1 no config: refused, nothing posted" '[ $rc -eq 1 ] && [[ "$out" == *REPO* ]] && [ ! -e $T/gh.log ]'

echo 'REPO=OWNER/REPO' > "$CONFIG"
out=$(sh "$S" 2>&1); rc=$?
check "2 posts both windows (2 issues)" '[ $rc -eq 0 ] && [ "$(calls create)" = 2 ]'
check "3 titles: time, count, result" 'grep -q "gsu run 2026-12-06 23:41: 5 cmds, 1 unplanned" $T/gh.log && grep -q "gsu run 2026-12-07 10:15: 2 cmds, OK" $T/gh.log'
check "4 label sudo-window, repo from config" '[ "$(grep "^issue|create" $T/gh.log | grep -c "|--label|sudo-window|")" = 2 ] && grep "^issue|create" $T/gh.log | grep -q -- "-R|OWNER/REPO"'
check "5 body has the plan, comment has the audit" 'grep -q "# Sudo plan: test 20261206-234110" $T/bodies && grep -q "## NOT IN THE PLAN" $T/bodies'
check "5b issue body starts with a [Ln] tag (#414)" 'grep -q "^\[L[1-4][] ]" $T/bodies'
check "6 every issue closed" '[ "$(calls close)" = 2 ]'
check "7 markers keep the issue URL" 'grep -q "issues/1" $AD/20261206-234110.md.posted && grep -q "issues/2" $AD/20261207-101500.md.posted'

out=$(sh "$S" 2>&1); rc=$?
check "8 rerun: nothing new posted" '[ $rc -eq 0 ] && [ "$(calls create)" = 2 ]'

audit 20261208-090000 1 0 noplan
out=$(FAKE_GH_FAIL=1 sh "$S" 2>&1); rc=$?
check "9 gh fails: error, no marker (retried later)" '[ $rc -ne 0 ] && [ ! -e $AD/20261208-090000.md.posted ]'
out=$(sh "$S" 2>&1); rc=$?
check "10 next run posts it" '[ $rc -eq 0 ] && [ "$(calls create)" = 3 ] && [ -e $AD/20261208-090000.md.posted ]'
check "11 old audit without plan: says so" 'grep -q "plan not included" $T/bodies'

echo junk > "$AD/notes.md"
out=$(sh "$S" 2>&1); rc=$?
check "12 other file names ignored" '[ $rc -eq 0 ] && [ "$(calls create)" = 3 ]'

audit 20261209-080000 1 0
out=$(FAKE_GH_FAIL_COMMENT=1 sh "$S" 2>&1); rc=$?
check "12b comment fails: issue made, not marked posted" '[ $rc -ne 0 ] && [ "$(calls create)" = 4 ] && [ ! -e $AD/20261209-080000.md.posted ] && grep -q "issues/4" $AD/20261209-080000.md.issue'
out=$(sh "$S" 2>&1); rc=$?
check "12c retry reuses that issue (no second one)" '[ $rc -eq 0 ] && [ "$(calls create)" = 4 ] && grep -q "issues/4" $AD/20261209-080000.md.posted && [ ! -e $AD/20261209-080000.md.issue ]'

# installer, with a fake systemctl (logs its calls)
printf '#!/bin/sh\necho "$*" >> "%s/systemctl.log"\n' "$T" > "$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
I=$HERE/install-sudo-audit-github-record.sh
out=$(UNIT_DIR=$T/units CONFIG=$T/new.env sh "$I" 2>&1); rc=$?
check "13 installer without repo or config: usage" '[ $rc -eq 2 ] && [ ! -e $T/units ]'
out=$(UNIT_DIR=$T/units CONFIG=$T/new.env sh "$I" OWNER/REPO 2>&1); rc=$?
check "14 installer: config, units, path enabled" '[ $rc -eq 0 ] && grep -qx "REPO=OWNER/REPO" $T/new.env && grep -q "PathChanged=$STATE_DIR/sudo-audits" $T/units/claude-sudo-audit-post.path && grep -q "ExecStart=/bin/sh $HERE/post-sudo-audits-to-github.sh" $T/units/claude-sudo-audit-post.service && grep -q "enable --now claude-sudo-audit-post.path" $T/systemctl.log'
check "14b hourly retry timer installed and enabled" 'grep -qx "OnCalendar=hourly" $T/units/claude-sudo-audit-post.timer && grep -q "enable --now claude-sudo-audit-post.timer" $T/systemctl.log'
check "15 service PATH has the folder of gh" 'grep -q "Environment=PATH=$T/bin:" $T/units/claude-sudo-audit-post.service'
out=$(UNIT_DIR=$T/units CONFIG=$T/new.env sh "$I" undo 2>&1); rc=$?
check "16 undo: units gone, config kept" '[ $rc -eq 0 ] && [ ! -e $T/units/claude-sudo-audit-post.path ] && [ ! -e $T/units/claude-sudo-audit-post.timer ] && [ -e $T/new.env ]'

# Username and hostname never reach GitHub (fake test-only values).
audit 20261210-090000 1 0
printf '    pwd=/home/fakeuser1/x ; fakeuser1 : TTY on fakehost-9 ; xfakeuser1x\n' >> "$AD/20261210-090000.md"  # test-only fake values
printf '## Plan as granted\n$ sudo ls /home/fakeuser1\n' >> "$AD/20261210-090000.md"  # test-only fake value
rm -f "$T/bodies"
out=$(MASK_USER=fakeuser1 MASK_HOST=fakehost-9 sh "$S" 2>&1); rc=$?  # test-only fake values
check "20 posted text: username and hostname masked (USER, SERVER)" '[ $rc -eq 0 ] && ! grep -q "fakeuser1\b\|fakehost-9" "$T/bodies" && grep -q "/home/USER/x ; USER : TTY on SERVER" "$T/bodies"'  # test-only fake values
check "20b only whole words are masked" 'grep -q "xfakeuser1x" "$T/bodies"'  # test-only fake value

# v2 (#106 F4): root's copy is the source; differences are flagged.
audit 20261211-090000 3 0
mkdir -p "$T/rootlog/20261211-090000"; cp "$AD/20261211-090000.md" "$T/rootlog/20261211-090000/audit.md"
rm -f "$T/bodies"; out=$(sh "$S" 2>&1); rc=$?
check "21 same copies: posted, source = root's copy" '[ $rc -eq 0 ] && grep -q "Source: root.s copy" "$T/bodies" && ! grep -q DIFFERS "$T/bodies"'
audit 20261211-100000 4 1
mkdir -p "$T/rootlog/20261211-100000"; cp "$AD/20261211-100000.md" "$T/rootlog/20261211-100000/audit.md"
sed -i 's/^## NOT IN THE PLAN/## All commands were in the plan/; s/^    true$//; s/(4)/(1)/' "$AD/20261211-100000.md"  # Claude edits its copy
rm -f "$T/bodies"; out=$(sh "$S" 2>&1); rc=$?
check "22 user copy edited: root's text posted, DIFFERS flagged" '[ $rc -eq 0 ] && grep -q "DIFFERS" "$T/bodies" && grep -q "## NOT IN THE PLAN" "$T/bodies" && grep -q "4 cmds, 1 unplanned" "$T/gh.log"'
audit 20261211-110000 1 0
rm -f "$T/bodies"; out=$(sh "$S" 2>&1); rc=$?
check "23 no root copy: user copy, says so" '[ $rc -eq 0 ] && grep -q "root.s copy not readable" "$T/bodies"'

rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
