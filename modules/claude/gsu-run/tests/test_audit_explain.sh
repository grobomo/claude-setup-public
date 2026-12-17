#!/usr/bin/env bash
# Tests for step_words / explained_by in claude-sudo-window.sh
# (v10, #99): which sensitive-file changes count as planned.
# No root needed: the two functions are cut out of the script.
# shellcheck disable=SC2016
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^step_words() {/,/^}/p;/^explained_by() {/,/^}/p' \
  "$HERE/claude-sudo-window.sh" > "$T/f.sh"
# shellcheck disable=SC1091
. "$T/f.sh"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
mk() { mkdir -p "$T/$1"; printf '%b' "$2" > "$T/$1/run.log"; printf '%b' "${3:-}" > "$T/$1/sudo-commands.txt"; step_words "$T/$1" > "$T/$1/w"; }

# the real 2026-12-10 window (#99 auditread)
mk a '== step 3 (gsu-run): groupadd -r auditread\n== step 4 (gsu-run): usermod -aG auditread USER1\n'
check "1 groupadd explains /etc/group" '[ "$(explained_by /etc/group "$T/a/w")" = groupadd ]'
check "2 ... and /etc/gshadow" 'explained_by /etc/gshadow "$T/a/w" >/dev/null'
check "3 usermod explains /etc/passwd" '[ "$(explained_by /etc/passwd "$T/a/w")" = usermod ]'
check "4 sudoers never explained" '! explained_by /etc/sudoers "$T/a/w"'
check "5 authorized_keys never explained" '! explained_by /root/.ssh/authorized_keys "$T/a/w"'
mk b '== step 1 (gsu-run): sh -c "groupadd x"\n'
check "6 sh -c hides the command: not explained" '! explained_by /etc/group "$T/b/w"'
mk c '== step 2 skipped (check was fail): groupadd x\n'
check "7 skipped step does not explain" '! explained_by /etc/group "$T/c/w"'
mk d '' '/usr/sbin/useradd -m x\n'
check "8 sudo command (with folder) explains" '[ "$(explained_by /etc/shadow "$T/d/w")" = useradd ]'
mk e '== step 1 (private, output not saved): passwd x\n'
check "9 private step counts" '[ "$(explained_by /etc/shadow "$T/e/w")" = passwd ]'
check "10 passwd does not explain /etc/group" '! explained_by /etc/group "$T/e/w"'
mk f '== step 1 (gsu-run): groupaddx y\n'
check "11 look-alike word does not match" '! explained_by /etc/group "$T/f/w"'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
