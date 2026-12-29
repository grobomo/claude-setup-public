#!/bin/bash
# Tests #4088, #4127: deploy-main restores a .service whose .path is
# installed, from the installer in the live tree, with one log line.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/deploy-main"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "$OUT"; F=$((F+1)); fi; }
export XDG_STATE_HOME=$T/xdg HOME=$T/home
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
mkdir -p "$T/units" "$T/state" "$HOME/.local/bin" "$T/seed/modules/claude/gsu-run"
cd "$T/seed" && git init -q -b main
G=modules/claude/gsu-run
echo inst.sh >"$G/unit-installers.list"
cat >"$G/inst.sh" <<'EOS'
#!/bin/sh
echo "[Service]" >"$UNIT_DIR/demo.service"
EOS
git add -A && git commit -qm one && git clone -q --bare . "$T/remote.git"
git clone -q "$T/remote.git" "$T/live"
printf '#!/bin/bash\necho "$*" >>"%s/sclog"\n' "$T" >"$T/sc"
chmod +x "$T/sc"; : >"$T/sclog"
export LIVE=$T/live REMOTE=origin STATE_DIR=$T/state UNIT_DIR=$T/units
export SYSTEMCTL=$T/sc ALARM_CMD='' SCOPE_CMD=true PAIN_CMD=true HEALTH_CMD=''
export HEAL_CMD=true PROBE_CMD=true
echo '[Path]' >"$T/units/demo.path"
echo '[Path]' >"$T/units/other.path"; echo x >"$T/units/other.service"
OUT=$("$S" 2>&1)
LOG=$(cat "$T/state"/deploy-main.log 2>/dev/null; echo "$OUT")
chk "missing service restored" 'grep -q "^\[Service\]" $T/units/demo.service'
chk "one log line" '[ "$(echo "$LOG" | grep -c "restored missing demo.service")" = 1 ]'
chk "daemon-reload ran" 'grep -q daemon-reload $T/sclog'
chk "restored path reset-failed" 'grep -qx "reset-failed demo.path" $T/sclog'
chk "restored path started" 'grep -qx "start demo.path" $T/sclog'
chk "restart log line" 'echo "$LOG" | grep -q "restarted demo.path"'
chk "untouched path not restarted" '! grep -q other.path $T/sclog'
chk "path with service untouched" '[ "$(cat $T/units/other.service)" = x ]'
: >"$T/sclog"; OUT=$("$S" 2>&1)
chk "second run: no restore, no reload" '! grep -q daemon-reload $T/sclog'
chk "second run: no restart" '! grep -q "start demo.path" $T/sclog'
echo "$P passed, $F failed"; [ $F = 0 ]
