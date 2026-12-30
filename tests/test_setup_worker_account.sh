#!/bin/bash
# shellcheck disable=SC2034,SC2155  # vars read inside eval in t()
# Test tools/setup-worker-account with a fake HOME (no real worker,
# no sudo): RUN runs steps as me with HOME=fake; a local bare repo
# stands in for GitHub; PREP is a stub first-run script.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 failn=0
t() { if eval "$2"; then pass=$((pass+1)); else failn=$((failn+1)); echo "FAIL: $1"; fi; }
mkdir -p "$T/home" "$T/src"
printf '#!/bin/sh\necho fake gh\n' >"$T/src/gh"; chmod +x "$T/src/gh"
git init -q --bare "$T/repo.git"
cat >"$T/prep.sh" <<'EOF'
mkdir -p "$HOME/.claude"
f=$HOME/.claude/settings.json
[ -s "$f" ] || echo '{}' >"$f"
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d.setdefault("permissions",{})["defaultMode"]="bypassPermissions";json.dump(d,open(p,"w"))' "$f"
EOF
printf 'REPO=own/board\nPUBLIC_REPO=own/pub\nTOKEN=secret\n' >"$T/my-board.env"
export BOARD_ENV=$T/my-board.env
export RUN="env HOME=$T/home" GH_BIN=$T/src/gh REPO_URL=$T/repo.git \
  ME=$(id -un) PREP=$T/prep.sh SKIP_RULES=1 SYSTEMCTL=true
S=$R/tools/setup-worker-account

t "usage: no user -> 2" '"$S" >/dev/null 2>&1; [ $? = 2 ]'
t "usage: bad user -> 2" '"$S" root >/dev/null 2>&1; [ $? = 2 ]'
t "check on empty home fails" '! "$S" --check claude3 >/dev/null 2>&1'
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\n' "$T" >"$T/board"; chmod +x "$T/board"
export BOARD=$T/board
out=$("$S" claude3 2>&1); rc=$?
t "step 8: board ensure-agent claude3 (#665)" '[ "$(cat "$T/board.log")" = "ensure-agent claude3" ]'
t "setup exit 0" '[ $rc = 0 ]'
t "no FAIL lines" '! grep -q FAIL <<<"$out"'
t "gh installed, 755" '[ -x "$T/home/.local/bin/gh" ]'
t "hook added once" '[ "$(grep -c record-claude-status "$T/home/.claude/settings.json")" = 1 ]'
t "notice hook added once" '[ "$(grep -c worker-p0-notice "$T/home/.claude/settings.json")" = 1 ]'
t "notice hook installed" '[ -x "$T/home/.local/bin/worker-p0-notice.py" ]'
t "bypass kept" 'grep -q bypassPermissions "$T/home/.claude/settings.json"'
t "default ACL" 'getfacl -p "$T/home/.local/state/claude-setup/status" | grep -q "^default:user:$ME:r--"'
t "friction timer unit installed (#2230)" 'grep -q "04:00" "$T/home/.config/systemd/user/friction-record.timer" && grep -q "$T/home/claude-setup-public/modules/claude/daily-reflection/friction_trend.py" "$T/home/.config/systemd/user/friction-record.service"'
t "friction dir 750, manager ACL (#2230)" '[ "$(stat -c %a "$T/home/.local/state/claude-setup/friction")" != 700 ] && getfacl -p "$T/home/.local/state/claude-setup/friction" | grep -q "^default:user:$ME:r--"'
t "git name" '[ "$(HOME=$T/home git config --global user.name)" = claude3 ]'
"$S" claude3 >/dev/null 2>&1; rc=$?
t "second run idempotent" '[ $rc = 0 ] && [ "$(grep -c record-claude-status "$T/home/.claude/settings.json")" = 1 ]'
t "verify hook once after 2 runs (#1235)" '[ "$(grep -c block-user-systemd-verify "$T/home/.claude/settings.json")" = 1 ]'
# the installed copy is what settings.json runs: it must block the
# plain form and allow the XDG_RUNTIME_DIR form (#1235)
vh() { printf '{"tool_input":{"command":"%s"}}' "$1" | HOME=$T/home sh -c "$(python3 -I -c 'import json,sys;print([h["command"] for e in json.load(open(sys.argv[1]))["hooks"]["PreToolUse"] for h in e["hooks"] if "systemd-verify" in h["command"]][0])' "$T/home/.claude/settings.json")" 2>/dev/null; }
sa=systemd-analyze  # split so the lint does not match a test string
t "verify hook blocks plain verify (exit 2)" 'vh "$sa --user verify x"; [ $? = 2 ]'
t "verify hook allows XDG_RUNTIME_DIR form" 'vh "XDG_RUNTIME_DIR=\$D systemd-analyze --user verify x"'
rm -f "$T/board.log"; "$S" --check claude3 >/dev/null 2>&1
t "check-only does not touch the board (#665)" '[ ! -e "$T/board.log" ]'
# #890: gsu runs this under runuser -l (login PATH, no shim). Step 9
# must still find gh: the shim first, which runs the real gh (GH_BIN).
cat >"$T/board" <<EOF
#!/bin/sh
command -v gh >"$T/which.log"
GH_SHIM_SKIP=1 gh >"$T/gh.log" 2>&1
EOF
PATH=/usr/bin:/bin "$S" claude3 >/dev/null 2>&1
t "step 9: gh is the shim under a login PATH (#890)" '[ "$(cat "$T/which.log")" = "$R/tools/gh-shim/gh" ]'
t "step 9: shim reaches the real gh (#890)" '[ "$(cat "$T/gh.log")" = "fake gh" ]'
printf '#!/bin/sh\nexit 1\n' >"$T/board"
out=$("$S" claude3 2>&1); rc=$?
t "ensure-agent failure only warns (#665)" '[ $rc = 0 ] && grep -q "step 9 failed" <<<"$out"'
# #713: worker board.env, names only, read-card works from it
W=$T/home/.config/claude-setup/board.env
t "board.env has REPO and PUBLIC_REPO only" '[ "$(cat "$W")" = "REPO=own/board
PUBLIC_REPO=own/pub" ]'
t "board.env has no token, mode 600" '! grep -q secret "$W" && [ "$(stat -c %a "$W")" = 600 ]'
printf '#!/bin/sh\nfor a; do :; done; echo "$a" >"%s/gh.arg"; echo "{\\"title\\":\\"x\\"}"\n' "$T" >"$T/fakegh"; chmod +x "$T/fakegh"
env -u REPO HOME=$T/home BOARD_CONFIG=$W GH=$T/fakegh python3 -I "$R/tools/read-card" 5 >/dev/null 2>&1
t "read-card finds repo from worker file" '[ "$(cat "$T/gh.arg")" = "repos/own/board/issues/5" ]'
BOARD_ENV=$T/none "$S" --check claude3 >/dev/null 2>&1
t "no REPO/PUBLIC_REPO source -> step skipped, setup ok" 'BOARD_ENV=$T/none "$S" claude3 2>&1 | grep -q "step 8 skipped"'
printf 'REPO=own/other\nPUBLIC_REPO=own/pub\n' >"$T/my-board.env"
t "M8 changed repo -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "re-run repairs board.env" '"$S" --check claude3 >/dev/null 2>&1'
rm "$W"
t "M9 lost board.env -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
# mutations: each verify check must notice its own damage
echo x >>"$T/home/.local/bin/gh"
t "M1 changed gh -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "re-run repairs gh" '"$S" --check claude3 >/dev/null 2>&1'
echo '{}' >"$T/home/.claude/settings.json"
t "M2 lost hook -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
setfacl -k "$T/home/.local/state/claude-setup/status"
t "M3 lost ACL -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
HOME=$T/home git config --global user.name wrong
t "M4 git name -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
rm "$T/home/.local/bin/worker-p0-notice.py"
t "M5 lost notice hook file -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["hooks"]["PreToolUse"]=[e for e in d["hooks"]["PreToolUse"] if "worker-p0" not in str(e)];json.dump(d,open(p,"w"))' "$T/home/.claude/settings.json"
t "M6 lost notice hook entry -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["hooks"]["PreToolUse"]=[e for e in d["hooks"]["PreToolUse"] if "systemd-verify" not in str(e)];json.dump(d,open(p,"w"))' "$T/home/.claude/settings.json"
t "M10 lost verify hook entry -> check fails (#1235)" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "attribution hidden after setup" 'grep -q "\"pr\": \"\"" "$T/home/.claude/settings.json"'
t "bypass kept with attribution" 'grep -q bypassPermissions "$T/home/.claude/settings.json"'
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));del d["attribution"];json.dump(d,open(p,"w"))' "$T/home/.claude/settings.json"
t "M7 no attribution.pr -> check fails" '! "$S" --check claude3 >/dev/null 2>&1'
"$S" claude3 >/dev/null 2>&1
t "re-run restores attribution.pr" '"$S" --check claude3 >/dev/null 2>&1'
# #888: --list-sources prints the repo files it copies, no board.env needed
t "list-sources: the 10 repo files" '[ "$(BOARD_ENV=/nonexistent "$S" --list-sources | wc -l)" = 10 ] && BOARD_ENV=/nonexistent "$S" --list-sources | grep -qx modules/claude/subagent-models/worker-rules.md && BOARD_ENV=/nonexistent "$S" --list-sources | grep -qx modules/claude/continuous-work/record-claude-status.py && BOARD_ENV=/nonexistent "$S" --list-sources | grep -qx modules/claude/daily-reflection/install-friction-record.sh'
# #1273: the installer is its own sync trigger, and every $R/ path it
# references is listed (board, as-worker, gh-shim run as me: exempt)
LS=$(BOARD_ENV=/nonexistent "$S" --list-sources)
t "list-sources has the installer itself" 'echo "$LS" | grep -qx tools/setup-worker-account'
miss=
for p in $(grep -o '[$]R/[A-Za-z0-9_./-]*' "$S" | sed 's|^[$]R/||' | sort -u); do
  case $p in tools/board|tools/as-worker|tools/gh-shim|tools/gh-shim/) continue ;; esac
  [ -f "$p" ] || [ -f "$(dirname "$S")/../$p" ] || continue
  echo "$LS" | grep -qx "$p" || miss="$miss $p"
done
t "every \$R/ path in the script is listed:$miss" '[ -z "$miss" ]'
echo "setup_worker_account: $pass passed, $failn failed"
[ $failn = 0 ]
