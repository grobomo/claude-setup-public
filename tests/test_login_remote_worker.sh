#!/bin/bash
# shellcheck disable=SC2034,SC2155  # vars read inside eval in t()
# shellcheck disable=SC2016  # test snippets are eval-ed
# Tests tools/login-remote-worker with a fake ssh, sudo and runuser
# (no network, no real user). The fake ssh runs the remote command
# string through `sh -c`, like a real remote login shell would, so
# the quoting layers are really exercised.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=${KEEP:-$(mktemp -d)}; [ -n "${KEEP:-}" ] || trap 'rm -rf "$T"' EXIT
pass=0 failn=0
t() { if eval "$2"; then pass=$((pass+1)); else failn=$((failn+1)); echo "FAIL: $1"; fi; }
# no host board.env: give the tool its own (#776)
printf "REPO=OWNER/NAME\nPUBLIC_REPO=OWNER/NAME\n" >"$T/board.env"; export BOARD_ENV=$T/board.env REPO=OWNER/NAME
mkdir -p "$T/bin" "$T/home" "$T/lib" "$T/src"
LOG=$T/ssh.log
# fake ssh: log argv, find the host after "--", run the rest as the
# remote shell would. FAKE_SSH_DOWN=1: unreachable.
cat >"$T/bin/ssh" <<'S'
#!/bin/sh
[ -n "$FAKE_SSH_DOWN" ] && { echo "ssh: connect timed out" >&2; exit 255; }
printf '%s\n' "$*" | tr '\n' ' ' >>"$FAKE_LOG"; echo >>"$FAKE_LOG"
while [ "$1" != -- ]; do shift; done; shift
shift   # host
exec sh -c "$*"
S
cat >"$T/bin/sudo" <<'S'
#!/bin/sh
[ "$1" = -n ] || exit 9; shift; exec "$@"
S
# fake runuser -l USER -c STR: HOME per user; USER's own env only
cat >"$T/bin/runuser" <<'S'
#!/bin/sh
[ "$1" = -l ] && [ "$3" = -c ] || exit 9
mkdir -p "$FAKE_HOMES/$2"; cd "$FAKE_HOMES/$2" || exit 9
exec env HOME="$FAKE_HOMES/$2" sh -c "$4"
S
chmod +x "$T/bin/"*
# fake login scripts (root-owned in real life): record, read stdin
for n in login-github-with-token.sh login-claude-with-setup-token.sh; do
  cat >"$T/lib/$n" <<'S'
#!/bin/sh
echo "$0 GH=${GH:-} tty=$([ -t 0 ] && echo y || echo n)" >>"$FAKE_RAN"
[ -n "$FAKE_LOGIN_FAIL" ] && exit 1
case $0 in *github*) mkdir -p "$HOME/.fakegh"; touch "$HOME/.fakegh/ok";;
  *) mkdir -p "$HOME/.config/claude-setup"; echo sk-ant-oat-FAKE >"$HOME/.config/claude-setup/claude-oauth-token";; esac
S
  chmod +x "$T/lib/$n"
done
# fake claude on PATH; fake gh: auth status ok once logged in
printf '#!/bin/sh\nexit 0\n' >"$T/bin/claude"
cat >"$T/src/gh" <<'S'
#!/bin/sh
[ "$1 $2" = "auth status" ] && [ -e "$HOME/.fakegh/ok" ]
S
chmod +x "$T/bin/claude" "$T/src/gh"
git init -q --bare "$T/repo.git"
cat >"$T/prep.sh" <<'EOF2'
mkdir -p "$HOME/.claude"
f=$HOME/.claude/settings.json
[ -s "$f" ] || echo '{}' >"$f"
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d.setdefault("permissions",{})["defaultMode"]="bypassPermissions";json.dump(d,open(p,"w"))' "$f"
EOF2
export PATH=$T/bin:$PATH SSH_BIN=$T/bin/ssh LIBX=$T/lib FAKE_LOG=$LOG \
  FAKE_RAN=$T/ran.log FAKE_HOMES=$T/home GH_BIN=$T/src/gh \
  REPO_URL=$T/repo.git ME=$(id -un) PREP=$T/prep.sh
L=$R/tools/login-remote-worker
: >"$LOG"; : >"$T/ran.log"

# -- usage and strict names (nothing may reach ssh)
for bad in "vps2 root" "vps2 claude1" "vps2 claude10" "vps2 claude5;id" \
  "vps2 CLAUDE5" "-oProxyCommand=x claude5" "Vps2 claude5" "a..b claude5" \
  "vps2 claude5 extra" "vps2"; do
  # shellcheck disable=SC2086
  "$L" $bad >/dev/null 2>&1; rc=$?
  t "refuse: $bad" '[ $rc = 2 ] && [ ! -s "$LOG" ]'
done
"$L" "vps2 x" claude5 >/dev/null 2>&1; rc=$?
t "refuse: host with space" '[ $rc = 2 ] && [ ! -s "$LOG" ]'
"$L" "" claude5 >/dev/null 2>&1; rc=$?
t "refuse: empty host" '[ $rc = 2 ]'
"$L" --run vps2 root id >/dev/null 2>&1; rc=$?
t "refuse: --run bad user" '[ $rc = 2 ] && [ ! -s "$LOG" ]'

# -- full run, real setup-worker-account against the fake remote
out=$("$L" vps2 claude5 2>&1); rc=$?
t "full run exit 0" '[ $rc = 0 ]'
t "no FAIL lines" '! grep -q "^FAIL" <<<"$out"'
H=$T/home/claude5
t "gh installed remotely" '[ -x "$H/.local/bin/gh" ]'
t "repo cloned" '[ -d "$H/claude-setup-public/.git" ]'
t "git identity" '[ "$(HOME=$H git config --global user.name)" = claude5 ]'
t "both login scripts ran, in order" '[ "$(sed "s| .*||; s|.*/||" "$T/ran.log" | tr "\n" " ")" = "login-github-with-token.sh login-claude-with-setup-token.sh " ]'
t "GH path given to github login" 'grep -q "GH=$H/.local/bin/gh" "$T/ran.log"'
t "login runs used ssh -t, setup did not" '[ "$(grep -c -- " -t " "$LOG")" = 2 ]'
t "every ssh: BatchMode, no forwarding" '! grep -v -- "-o BatchMode=yes .*-o ForwardAgent=no" "$LOG" | grep -q .'
t "every command goes through sudo -n runuser -l" '! grep -v -- "-- vps2 sudo -n runuser -l claude5 -c" "$LOG" | grep -q .'
t "steps printed" 'grep -q "^== 5 check" <<<"$out"'

# -- second run: logins skipped, nothing asked
: >"$T/ran.log"
out=$("$L" vps2 claude5 2>&1); rc=$?
t "second run exit 0, logins skipped" '[ $rc = 0 ] && [ ! -s "$T/ran.log" ] && [ "$(grep -c "already logged in" <<<"$out")" = 2 ]'
"$L" --relogin vps2 claude5 >/dev/null 2>&1; rc=$?
t "--relogin runs both again" '[ $rc = 0 ] && [ "$(wc -l <"$T/ran.log")" = 2 ]'

# -- quoting: hostile argv reaches the worker as plain data
rm -f "$T/pwned"
"$L" --run vps2 claude5 sh -c 'printf "%s|" "$@" >out.txt' _ "a b" "it's" '$(touch '"$T"'/pwned)' ';touch '"$T"'/pwned' >/dev/null 2>&1
t "quoting: args intact" '[ "$(cat "$H/out.txt")" = "a b|it'"'"'s|\$(touch $T/pwned)|;touch $T/pwned|" ]'
t "quoting: nothing executed" '[ ! -e "$T/pwned" ]'
# stdin passes through (setup-worker-account streams files)
echo payload | "$L" --run vps2 claude5 sh -c 'cat >in.txt' >/dev/null 2>&1
t "stdin passes through" '[ "$(cat "$H/in.txt")" = payload ]'

# -- failures stop early and say so
: >"$T/ran.log"
out=$(FAKE_SSH_DOWN=1 "$L" vps2 claude6 2>&1); rc=$?
t "host down: exit 1, nothing ran" '[ $rc = 1 ] && grep -q "FAILED: host unreachable" <<<"$out" && [ ! -s "$T/ran.log" ]'
mv "$T/lib/login-claude-with-setup-token.sh" "$T/lib/x"
out=$("$L" vps2 claude7 2>&1); rc=$?
t "script not installed: exit 1, no setup" '[ $rc = 1 ] && grep -q "not installed" <<<"$out" && [ ! -d "$T/home/claude7/claude-setup-public" ]'
mv "$T/lib/x" "$T/lib/login-claude-with-setup-token.sh"
out=$(FAKE_LOGIN_FAIL=1 "$L" vps2 claude8 2>&1); rc=$?
t "github login fails: exit 1, claude login not tried" '[ $rc = 1 ] && grep -q "FAILED: GitHub login" <<<"$out" && [ "$(wc -l <"$T/ran.log")" = 1 ]'

# -- no secret handling here: the tool never reads stdin itself
t "tool has no tee/log of the session" '! grep -E "(^|[^a-z])(tee|script -)" "$L" | grep -v "^#" | grep -q .'

echo "passed $pass, failed $failn"; [ $failn = 0 ]
