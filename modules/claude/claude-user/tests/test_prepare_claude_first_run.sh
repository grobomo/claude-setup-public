#!/bin/sh
# Root only, throwaway container: makes user pcfr-test.
# shellcheck disable=SC2015  # ok/bad always return 0
# podman run --rm -v $PWD:/t:ro,Z almalinux:10 \
#   sh /t/tests/test_prepare_claude_first_run.sh
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S="$HERE/prepare-claude-first-run.sh"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
[ "$(id -u)" = 0 ] || { echo "needs root (container)"; exit 2; }
useradd -m pcfr-test
H=/home/pcfr-test
printf '#!/bin/sh\necho "9.9.9 (Claude Code)"\n' > /usr/local/bin/fakeclaude
chmod +x /usr/local/bin/fakeclaude
export CLAUDE_BIN=/usr/local/bin/fakeclaude
q() { python3 -c "import json;d=json.load(open('$H/.claude.json'));print($1)"; }

# 1. Fresh account.
sh "$S" pcfr-test >/dev/null && ok || bad "rc"
[ "$(q 'd["hasCompletedOnboarding"]')" = True ] && ok || bad onboarding
[ "$(q 'd["lastOnboardingVersion"]')" = 9.9.9 ] && ok || bad version
[ "$(q "d['projects']['$H']['hasTrustDialogAccepted']")" = True ] && ok || bad trust
[ "$(stat -c '%U %a' $H/.claude.json)" = "pcfr-test 600" ] && ok ||
    bad "owner/mode $(stat -c '%U %a' $H/.claude.json)"

# 2. Existing keys kept, idempotent.
runuser -u pcfr-test -- python3 -c "import json;p='$H/.claude.json';d=json.load(open(p));d['keep']=1;d['projects']['/x']={'a':2};json.dump(d,open(p,'w'))"
sh "$S" pcfr-test >/dev/null && ok || bad "rc2"
[ "$(q 'd["keep"]')" = 1 ] && ok || bad "key lost"
[ "$(q "d['projects']['/x']['a']")" = 2 ] && ok || bad "project lost"

# 3. --bypass is opt-in; keeps other settings; backup first.
SJ=$H/.claude/settings.json
# Since #4150 settings.json holds cleanupPeriodDays; it must not hold bypass keys.
python3 -c "import json,sys;d=json.load(open('$SJ'));sys.exit(0 if d.get('cleanupPeriodDays')==7 and 'permissions' not in d and 'skipDangerousModePermissionPrompt' not in d else 1)" && ok || bad "settings.json wrong without --bypass"
runuser -u pcfr-test -- sh -c "mkdir -p $H/.claude && echo '{\"theme\":\"dark\"}' > $SJ"
sh "$S" --bypass pcfr-test >/dev/null && ok || bad "rc bypass"
s() { python3 -c "import json;d=json.load(open('$SJ'));print($1)"; }
[ "$(s 'd["permissions"]["defaultMode"]')" = bypassPermissions ] && ok || bad mode
[ "$(s 'd["skipDangerousModePermissionPrompt"]')" = True ] && ok || bad skip
[ "$(s 'd["theme"]')" = dark ] && ok || bad "theme lost"
grep -q dark "$SJ.bak" && ok || bad "no backup"
[ "$(stat -c %U "$SJ")" = pcfr-test ] && ok || bad "owner $(stat -c %U "$SJ")"

# 5. Git identity set when unset, kept when set (#425). Needs git; the script skips it without.
if command -v git >/dev/null; then
    g() { runuser -u pcfr-test -- git config --global "$1"; }
    [ "$(g user.name)" = pcfr-test ] && ok || bad "git name"
    [ "$(g user.email)" = pcfr-test@users.noreply.example ] && ok || bad "git email"
    runuser -u pcfr-test -- git config --global user.name Mine
    sh "$S" pcfr-test >/dev/null && ok || bad "rc3"
    [ "$(g user.name)" = Mine ] && ok || bad "git name overwritten"
    runuser -u pcfr-test -- sh -c "cd $H && git init -q r && cd r && echo a>a && git add a && git commit -qm x" && ok || bad "commit fails"
else
    echo "note: git absent, git identity checks skipped"
fi

# 4. Usage errors.
sh "$S" >/dev/null 2>&1; [ $? = 2 ] && ok || bad "no arg"
sh "$S" no-such-user >/dev/null 2>&1; [ $? = 2 ] && ok || bad "bad user"

echo "test_prepare_claude_first_run: passed $pass, failed $fail"
[ "$fail" = 0 ]
