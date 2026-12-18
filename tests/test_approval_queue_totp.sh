#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #1259: approval-queue plan adds "$ gsu-totp" before a card whose
# steps hit TOTP_TRIGGERS; the real totp_unguarded (cut out of
# claude-sudo-window.sh) must accept it. No boundary: unchanged.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
G=$D/modules/claude/gsu-run/claude-sudo-window.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
export STATE_DIR=$T/state
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }
R=$T/repo; mkdir -p "$R/wiki/queue" "$T/bin"
printf '#!/bin/sh\necho ran\n' > "$T/bin/edit-sudoers"
printf '#!/bin/sh\necho ran\n' > "$T/bin/good"
chmod +x "$T/bin/"*
printf '%s\n' "# list" "$T/bin/edit-sudoers" "$T/bin/good" > "$R/wiki/queue/allowlist.txt"
printf '# Sudoers change\n%s a\n' "$T/bin/edit-sudoers" > "$R/wiki/queue/20.steps"
printf '# Harmless\n%s a\n' "$T/bin/good" > "$R/wiki/queue/21.steps"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
export APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/sudo-plans
export REPO_DIR=$R REF=origin/main BOARD_CMD=true SECRETARY_CMD=true GH=true
export REPO=OWNER/NAME
sed -n '/^TOTP_TRIGGERS=/p' "$G" > "$T/lib.sh"
sed -n '/^totp_unguarded() {/,/^}/p' "$G" >> "$T/lib.sh"
. "$T/lib.sh"
out=$($Q plan 20 2>&1); printf '%s\n' "$out" > "$T/p20"
t "1 boundary card: gsu-totp line comes before gsu-check" 'awk "/^\\\$ gsu-totp #20 /{a=NR} /^\\\$ gsu-check /{b=NR} END{exit !(a&&b&&a<b)}" "$T/p20"'
t "2 totp_unguarded accepts that plan" '[ -z "$(totp_unguarded "$T/p20")" ]'
sed '/gsu-totp/d' "$T/p20" > "$T/p20x"
t "3 without the line totp_unguarded refuses it" '[ -n "$(totp_unguarded "$T/p20x")" ]'
out=$($Q plan 21 2>&1)
t "4 no boundary: no gsu-totp line" '! grep -q gsu-totp <<< "$out"'
out=$($Q plan 20 21 2>&1); printf '%s\n' "$out" > "$T/p2"
t "5 two cards: exactly one gsu-totp, plan accepted" '[ "$(grep -c "^\$ gsu-totp" "$T/p2")" = 1 ] && [ -z "$(totp_unguarded "$T/p2")" ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
