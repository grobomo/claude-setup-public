#!/bin/bash
# Offline tests for tools/deploy-main (#289). Remote = local bare
# repo; systemctl and the card/alarm commands are fakes that log.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/deploy-main"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export XDG_STATE_HOME=$T/xdg  # #1462: never the real merge lock
# #4146: deploy-main renders installers with PATH=$HOME/.local/bin:
# /usr/local/bin:/usr/bin:/bin, and an installer needs gh on it. Own
# HOME with a stub gh there: same result on any host (RCA 0061).
export HOME=$T/home; mkdir -p "$HOME/.local/bin"
printf '#!/bin/sh\nexit 0\n' >"$HOME/.local/bin/gh"; chmod +x "$HOME/.local/bin/gh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
G() { git -C "$W/dev" "$@"; }
mk() {
  W=$T/w; rm -rf "$W"; mkdir -p "$W/units" "$W/state"
  git init -q -b main "$W/seed"
  (cd "$W/seed" && echo a >a.sh && echo '[Service]' >u.service \
    && git add -A && git commit -qm one \
    && git clone -q --bare . "$W/remote.git")
  git clone -q "$W/remote.git" "$W/live"
  git clone -q "$W/remote.git" "$W/dev"
  echo old >"$W/units/u.service"
  : >"$W/log"
  mkdir -p "$W/active" "$W/crash"
  # fake systemctl: is-active true iff $W/active/UNIT exists;
  # restart of a unit in $W/crash/ makes it inactive
  cat >"$W/sysctl" <<'EOS'
#!/bin/bash
echo "$*" >>"$W/log"
case "$1" in
  is-system-running) echo running ;;
  is-active) [ -e "$W/active/${@: -1}" ] ;;
  restart) [ ! -e "$W/crash/$2" ] || rm -f "$W/active/$2" ;;
esac
EOS
  printf '#!/bin/bash\necho "ALARM $*" >>"$W/log"\n' >"$W/alarm"
  printf '#!/bin/bash\necho "CARD $1 :: $2" >>"$W/log"\n' >"$W/card"
  printf '#!/bin/bash\necho "NOTE $1 :: $2" >>"$W/log"\n' >"$W/note"
  chmod +x "$W/sysctl" "$W/alarm" "$W/card" "$W/note"
  export W LIVE=$W/live REMOTE=origin STATE_DIR=$W/state
  export UNIT_DIR=$W/units SYSTEMCTL=$W/sysctl ALARM_CMD=$W/alarm
  export SCOPE_CMD=true PAIN_CMD=true
  export CARD_CMD=$W/card NOTE_CMD=$W/note HEALTH_CMD=
}
push() { G add -A && G commit -qm "$1" && G push -q origin main; }
run() { OUT=$("$S" 2>&1); RC=$?; }
head_of() { git -C "$W/live" rev-parse HEAD; }

mk; run
chk "nothing new: rc 0, silent, no reload" '[ $RC = 0 ] && [ -z "$OUT" ] && ! grep -q reload $W/log'
mk; echo 'echo hi' >"$W/dev/a.sh"; push two; run
chk "new commit: fast-forwarded" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ]'
chk "new commit: no alarm" '! grep -q ALARM $W/log'
# #1472: ok stamp only after a run past the fetch with no alarm
mk; run
chk "nothing new: ok stamp written, numeric" 'grep -qE "^[0-9]+$" $W/state/deploy-ok-stamp'
mk; echo y >"$W/dev/c.txt"; push three; run
chk "good deploy: ok stamp written" '[ -s $W/state/deploy-ok-stamp ] && ! ls $W/state | grep -q "deploy-ok-stamp\."'
mk; echo 'if then' >"$W/dev/a.sh"; push bad; run
chk "alarm run: no ok stamp" '[ ! -e $W/state/deploy-ok-stamp ]'
mk; REMOTE=nowhere run
chk "fetch failed: no ok stamp" '[ ! -e $W/state/deploy-ok-stamp ] && grep -q "fetch failed" $W/state/deploy-alarm.txt'
mk; echo 'if then' >"$W/dev/a.sh"; push bad; before=$(head_of); run
chk "syntax error: rc 1, rolled back" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ]'
chk "syntax error: alarm raised and filed" 'grep -q "ALARM.*syntax error in a.sh" $W/log && grep -q syntax $W/state/deploy-alarm.txt'
mk; echo x >"$W/dev/b.txt"; HEALTH_CMD='test ! -f b.txt' ; export HEALTH_CMD; push two; before=$(head_of); run
chk "failing HEALTH_CMD: rolled back + alarm" '[ "$(head_of)" = "$before" ] && grep -q "health check" $W/log'
chk "rollback removes the new file" '[ ! -e $W/live/b.txt ]'
mk; echo '[Service]
X=1' >"$W/dev/u.service"; push unit; run
chk "installed unit is copied + reloaded" 'grep -q X=1 $W/units/u.service && grep -q daemon-reload $W/log'
mk; echo '[Service]
X=1' >"$W/dev/u.service"; echo 'if then' >"$W/dev/a.sh"; push both; run
chk "rollback restores the old unit file" '[ "$(cat $W/units/u.service)" = "[Service]" ] && grep -q ALARM $W/log'
mk; echo y >"$W/dev/new.service"; push newunit; run
chk "unit not installed yet: not created" '[ ! -e $W/units/new.service ]'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; echo 'if then' >"$W/dev/a.sh"; push root; run
chk "root path: card opened, names the file" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/claude/gsu-run/g.sh" $W/log'
run
run; run
chk "rejected commit: one card, one alarm, no retry" '[ $(grep -c "^CARD" $W/log) = 1 ] && [ $(grep -c "^ALARM" $W/log) = 1 ]'
# #499: tests and Actions-only files make no gsu card
mk; mkdir -p "$W/dev/modules/hardening/tests" "$W/dev/modules/vps-builder/tests"
echo x >"$W/dev/modules/hardening/tests/t.sh"
echo x >"$W/dev/modules/vps-builder/tests/t.sh"
echo x >"$W/dev/modules/vps-builder/apply-approval-requests.py"
echo x >"$W/dev/modules/vps-builder/sign-log-cert.sh"
push noroot; run
chk "tests and Actions-only files: no card" '! grep -q "^CARD" $W/log'
mk; mkdir -p "$W/dev/modules/hardening" "$W/dev/modules/vps-builder/tests"
echo x >"$W/dev/modules/hardening/x.sh"
echo x >"$W/dev/modules/vps-builder/tests/t.sh"
echo x >"$W/dev/modules/vps-builder/site.yml"
push mixed; run
chk "hardening + vps-builder/site.yml: card, no test files" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/hardening/x.sh" $W/log && grep -q -- "- modules/vps-builder/site.yml" $W/log && ! grep -q -- "tests/t.sh" $W/log'
# #728: docs in a root module make no card
mk; mkdir -p "$W/dev/modules/claude/gsu-run"
echo x >"$W/dev/modules/claude/gsu-run/README.md"
push docs; run
chk "README.md in a root module: no card" '! grep -q "^CARD" $W/log'
# #541: gsu watcher files make no card; install.sh still does
mk; mkdir -p "$W/dev/modules/claude/gsu-run"
echo x >"$W/dev/modules/claude/gsu-run/install-watch-gsu-runs.sh"
echo x >"$W/dev/modules/claude/gsu-run/watch-gsu-runs.py"
push gsuw; run
chk "gsu watcher files only: no card" '! grep -q "^CARD" $W/log'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"
echo x >"$W/dev/modules/claude/gsu-run/watch-gsu-runs.py"
echo x >"$W/dev/modules/claude/gsu-run/install.sh"
push gsuw2; run
chk "watcher + gsu-run/install.sh: card names install.sh only" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/claude/gsu-run/install.sh" $W/log && ! grep -q -- "- modules/claude/gsu-run/watch-gsu" $W/log'
# #905: audit-record user files make no card; claude-sudo-window.sh does
mk; mkdir -p "$W/dev/modules/claude/gsu-run"
for f in install-sudo-audit-github-record.sh post-sudo-audits-to-github.sh retire-ran-sudo-plans.sh gsu-path; do
  echo x >"$W/dev/modules/claude/gsu-run/$f"
done
push audit; run
chk "audit record user files only: no card" '! grep -q "^CARD" $W/log'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"
echo x >"$W/dev/modules/claude/gsu-run/install-sudo-audit-github-record.sh"
echo x >"$W/dev/modules/claude/gsu-run/claude-sudo-window.sh"
push audit2; run
chk "audit installer + claude-sudo-window.sh: card names the root one only" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/claude/gsu-run/claude-sudo-window.sh" $W/log && ! grep -q -- "install-sudo-audit" $W/log'
# #1202: worker user units and the unit-installers list: no card
mk; mkdir -p "$W/dev/modules/system/maintenance" "$W/dev/modules/claude/gsu-run"
for e in sh service timer; do echo x >"$W/dev/modules/system/maintenance/clean-own-tmp.$e"; done
echo x >"$W/dev/modules/claude/gsu-run/unit-installers.list"
push userunits; run
chk "clean-own-tmp units + unit-installers.list: no card" '! grep -q "^CARD" $W/log'
mk; mkdir -p "$W/dev/modules/system/maintenance"
echo x >"$W/dev/modules/system/maintenance/clean-own-tmp.timer"
echo x >"$W/dev/modules/system/maintenance/setup-earlyoom.sh"
push userunits2; run
chk "clean-own-tmp + setup-earlyoom: card names earlyoom only" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/system/maintenance/setup-earlyoom.sh" $W/log && ! grep -q -- "clean-own-tmp" $W/log'
# #1107: a 100% rename of a root file is no change: no card
mk; mkdir -p "$W/seed/modules/claude/old-dir"
printf 'line1\nline2\nline3\nline4\nline5\n' >"$W/seed/modules/claude/old-dir/r.sh"
git -C "$W/seed" add -A; git -C "$W/seed" commit -qm root; git -C "$W/seed" push -q "$W/remote.git" HEAD:main
G pull -q origin main; git -C "$W/live" pull -q origin main
mkdir -p "$W/dev/modules/claude/gsu-run"
G mv modules/claude/old-dir/r.sh modules/claude/gsu-run/r.sh
push rename100; run
chk "pure rename into a root dir: no card" '! grep -q "^CARD" $W/log'
chk "pure rename: still deployed" '[ "$(head_of)" = "$(G rev-parse HEAD)" ]'
# rename plus an edit is a real change: card
mk; mkdir -p "$W/seed/modules/claude/old-dir"
printf 'line1\nline2\nline3\nline4\nline5\n' >"$W/seed/modules/claude/old-dir/r.sh"
git -C "$W/seed" add -A; git -C "$W/seed" commit -qm root; git -C "$W/seed" push -q "$W/remote.git" HEAD:main
G pull -q origin main; git -C "$W/live" pull -q origin main
mkdir -p "$W/dev/modules/claude/gsu-run"
G mv modules/claude/old-dir/r.sh modules/claude/gsu-run/r.sh
echo extra >>"$W/dev/modules/claude/gsu-run/r.sh"
push rename_edit; run
chk "rename plus edit: card names the file" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/claude/gsu-run/r.sh" $W/log'
# #469: no CARD_CMD/CARD_REPO -> REPO from BOARD_ENV, via gh
mk; printf 'REPO=o/board\n' >"$W/benv"; mkdir -p "$W/bin"
printf '#!/bin/bash\necho "GH $*" >>"$W/log"\n' >"$W/bin/gh"; chmod +x "$W/bin/gh"
mkdir -p "$W/dev/modules/claude/gsu-run"; echo z >"$W/dev/modules/claude/gsu-run/h.sh"; push root2
OUT=$(env -u CARD_CMD BOARD_ENV="$W/benv" BOARD_CONFIG="$W/benv" PATH="$W/bin:$PATH" "$S" 2>&1)
chk "no card env: gh card on the board.env repo" 'grep -q "^GH issue create -R o/board --title Needs gsu plan" $W/log && ! grep -q "could not open gsu card" $W/log'
echo 'echo fixed' >"$W/dev/a.sh"; push fix; run
chk "a newer fixed commit is deployed" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ]'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo 'if then' >"$W/dev/modules/claude/gsu-run/g.sh"; push rootbad; run
chk "root file is not syntax-checked (no rollback)" '[ $RC = 0 ] && ! grep -q ALARM $W/log'
mk; echo e >>"$W/live/a.sh"; echo 'echo n' >"$W/dev/c.sh"; push two; before=$(head_of); run
chk "local edit: not deployed, alarm" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "local edits" $W/log'
mk; echo l >"$W/live/l.txt"; git -C "$W/live" add l.txt; git -C "$W/live" commit -qm local; echo z >"$W/dev/z.txt"; push two; run
chk "diverged: not deployed, alarm" '[ $RC = 1 ] && grep -q "cannot fast-forward" $W/log'
mk; rm -rf "$W/live/.git"; run
chk "not a git clone: alarm, rc 1" '[ $RC = 1 ] && grep -q "not a git clone" $W/log'
mk; echo 'echo n' >"$W/dev/a.sh"; push two; exec 8>"$W/state/deploy-main.lock"; flock -n 8; before=$(head_of); run; exec 8>&-
chk "locked: second run does nothing" '[ $RC = 0 ] && [ "$(head_of)" = "$before" ]'
# ---- #1462: the shared merge lock
ML=$XDG_STATE_HOME/claude-setup/merge.lock
mk; echo 'echo n' >"$W/dev/a.sh"; push two; mkdir -p "$(dirname "$ML")"; exec 8>"$ML"; flock -n 8; before=$(head_of); MERGE_LOCK_WAIT=1 run
chk "merge lock held past wait: skip 1 logged, no deploy" '[ $RC = 0 ] && [ "$(head_of)" = "$before" ] && grep -q "merge lock busy, next tick (skip 1)" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
MERGE_LOCK_WAIT=1 run
chk "merge lock: skip 2 still quiet" '[ $RC = 0 ] && grep -q "(skip 2)" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
MERGE_LOCK_WAIT=1 run; exec 8>&-
chk "merge lock: 3rd skip in a row alarms" '[ $RC = 1 ] && grep -q "ALARM deploy-main: merge lock busy for 3 runs" $W/log'
run
chk "merge lock free: deploys, skip count reset" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && [ ! -e $W/state/deploy-merge-lock-skips.txt ]'
# #1576: a holder that lets go inside the wait -> this run deploys
mk; echo 'echo w' >"$W/dev/a.sh"; push two
flock "$ML" sleep 2 & HP=$!; sleep 0.3
MERGE_LOCK_WAIT=10 run; wait $HP
chk "merge lock freed within wait: deploys same run" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && ! grep -q "merge lock busy" $W/state/deploy-main.log'
# ---- #345: shebang checker, service restart, one card per set ----
mk; printf '#!/bin/bash\nif then\n' >"$W/dev/mytool"; push bad; before=$(head_of); run
chk "no extension, bash shebang: syntax error rolled back" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "syntax error in mytool" $W/log'
mk; printf '#!/usr/bin/env python3\ndef (:\n' >"$W/dev/pytool"; push bad; before=$(head_of); run
chk "no extension, python shebang: syntax error rolled back" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "syntax error in pytool" $W/log'
mk; printf 'not a script (\n' >"$W/dev/notes"; printf '#!/bin/bash\necho ok\n' >"$W/dev/okool"; push ok; run
chk "no extension, no shebang / valid script: deployed" '[ $RC = 0 ] && ! grep -q ALARM $W/log'
svc() { # unit running a script in the live tree
  mkdir -p "$W/dev/app"; echo 'print(1)' >"$W/dev/app/serve.py"; echo 'x=1' >"$W/dev/app/helper.py"
  G add -A; G commit -qm app; G push -q origin main; git -C "$W/live" pull -q --ff-only
  printf '[Service]\nExecStart=/usr/bin/python3 -I %s/app/serve.py\n' "$W/live" >"$W/units/app.service"
  touch "$W/active/app.service"; : >"$W/log"
}
mk; svc; echo 'x=2' >"$W/dev/app/helper.py"; push helper; run
chk "running service, changed file in its script dir: restarted" '[ $RC = 0 ] && grep -qx "restart app.service" $W/log'
mk; svc; echo 'z' >"$W/dev/other.txt"; push other; run
chk "unrelated change: service not restarted" '[ $RC = 0 ] && ! grep -q "^restart" $W/log'
mk; svc; rm "$W/active/app.service"; echo 'x=2' >"$W/dev/app/helper.py"; push helper; run
chk "stopped service: not restarted" '! grep -q "^restart" $W/log'
mk; svc; printf '[Service]\nType=oneshot\nExecStart=/bin/sh %s/app/serve.py\n' "$W/live" >"$W/units/app.service"; echo 'x=2' >"$W/dev/app/helper.py"; push helper; run
chk "oneshot unit: not restarted" '! grep -q "^restart" $W/log'
mk; svc; printf '[Service]\nExecStart=/bin/sh %s/tools/deploy-main\n' "$W/live" >"$W/units/app.service"; mkdir -p "$W/dev/tools"; echo x >"$W/dev/tools/t"; push t; run
chk "the deploy unit itself is never restarted" '! grep -q "^restart" $W/log'
mk; svc; touch "$W/crash/app.service"; echo 'x=2' >"$W/dev/app/helper.py"; push helper; before=$(head_of); run
chk "service dead after restart: rolled back, alarm" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "ALARM.*app.service not active" $W/log'
chk "rollback restarts the service again" '[ $(grep -c "^restart app.service" $W/log) = 2 ]'
mk; svc; echo 'x=2' >"$W/dev/app/helper.py"; HEALTH_CMD='false'; export HEALTH_CMD; push helper; run
chk "HEALTH_CMD fails: service restarted again on rollback" '[ $(grep -c "^restart app.service" $W/log) = 2 ] && grep -q "health check" $W/log'
mk; svc; printf '[Service]\nExecStart=/usr/bin/python3 -I %s/app/serve.py\nX=1\n' "$W/live" >"$W/dev/app.service"; printf '[Service]\nExecStart=/usr/bin/python3 -I %s/app/serve.py\nX=1\n' "$W/live" >"$W/dev/app.service"; push unitchg; run
chk "changed unit file of a running service: restarted" 'grep -qx "restart app.service" $W/log'
# one card per root file set
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo 'if then' >"$W/dev/modules/claude/gsu-run/g.sh"; echo 'if then' >"$W/dev/a.sh"; push r1; run
echo 'echo fixed' >"$W/dev/a.sh"; push r2; run
chk "rejected + newer commit, same root files: one card" '[ $(grep -c "^CARD" $W/log) = 1 ]'
echo y >>"$W/dev/modules/claude/gsu-run/g.sh"; echo 'echo m' >"$W/dev/m.sh"; push r3; run
chk "same root file set again later: still one card" '[ $(grep -c "^CARD" $W/log) = 1 ]'
mkdir -p "$W/dev/modules/hardening"; echo h >"$W/dev/modules/hardening/h.sh"; push r4; run
chk "a different root file set: a new card" '[ $(grep -c "^CARD" $W/log) = 2 ]'
# ---- #703: a #N subject comments on that card, no twin card ----
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; push "#77 gsu step"; run
chk "#N subject: note on card 77 with a Covers hint" 'grep -q "^NOTE 77 :: " $W/log && grep -q "Covers: #77" $W/log && grep -q -- "- modules/claude/gsu-run/g.sh" $W/log'
chk "#N subject: no twin card" '! grep -q "^CARD" $W/log'
echo y >>"$W/dev/modules/claude/gsu-run/g.sh"; push "#77 again"; run
chk "same root set again: no second note" '[ $(grep -c "^NOTE" $W/log) = 1 ]'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; push "no number"; run
chk "no #N subject: the old card, no note" 'grep -q "^CARD Needs gsu plan" $W/log && ! grep -q "^NOTE" $W/log'
# squash suffix (#PR) is a PR number, not a card (#744)
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; push "#721 Disk: x (part of #719) (#510)"; run
chk "squash suffix: notes 721 and 719, not 510" 'grep -q "^NOTE 721 " $W/log && grep -q "^NOTE 719 " $W/log && ! grep -q "^NOTE 510 " $W/log && ! grep -q "Covers:.*#510" $W/log'
mk; echo y >"$W/dev/a.sh"; push "#78 user-level change"; run
chk "#N subject but no root file: no note, no card" '! grep -q "^NOTE\|^CARD" $W/log'
# ---- #767: N.steps in the same merge: no gsu note for that card ----
mk; mkdir -p "$W/dev/modules/claude/gsu-run" "$W/dev/wiki/queue"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; echo s >"$W/dev/wiki/queue/754.steps"; push "#754 with steps"; run
chk "N.steps in the merge: no note, no card" '! grep -q "^NOTE\|^CARD" $W/log'
: >"$W/log"; run
chk "N.steps skipped: setid recorded, no later post" '! grep -q "^NOTE\|^CARD" $W/log && [ -s $W/state/deploy-carded-sets.txt ]'
mk; mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; push "#755 no steps"; run
chk "no N.steps: the note still posts" 'grep -q "^NOTE 755 " $W/log'
mk; mkdir -p "$W/dev/modules/claude/gsu-run" "$W/dev/wiki/queue"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"; echo s >"$W/dev/wiki/queue/754.steps"; push "#754 with #755 mixed"; run
chk "two cards, one with steps: note only the other" 'grep -q "^NOTE 755 " $W/log && ! grep -q "^NOTE 754 " $W/log && ! grep -q "Covers:.*#754" $W/log'
# ---- #442: live tree must be on main ----
mk; git -C "$W/live" checkout -q -b feat; echo n >"$W/dev/c.sh"; push two; before=$(head_of); run
chk "feature branch: not deployed, alarm names it" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "ALARM.*on feat, not main" $W/log'
mk; git -C "$W/live" checkout -q --detach; echo n >"$W/dev/c.sh"; push two; run
chk "detached HEAD: not deployed, alarm" '[ $RC = 1 ] && grep -q "ALARM.*detached HEAD" $W/log'
mk; git -C "$W/live" checkout -q -b feat; run
chk "feature branch, nothing new: still alarms" '[ $RC = 1 ] && grep -q ALARM $W/log'
# ---- #466: a manual git pull must not skip restarts ----
mk; svc; run
chk "first run seeds the state file, restarts nothing" '[ $RC = 0 ] && ! grep -q "^restart" $W/log && [ "$(cat $W/state/deploy-last-commit.txt)" = "$(head_of)" ]'
echo 'x=2' >"$W/dev/app/helper.py"; push helper; git -C "$W/live" pull -q --ff-only; run
chk "manual pull: service restarted anyway" '[ $RC = 0 ] && grep -qx "restart app.service" $W/log'
chk "manual pull: state file moves to the new commit" '[ "$(cat $W/state/deploy-last-commit.txt)" = "$(head_of)" ]'
: >"$W/log"; run
chk "after catch-up: nothing more to do" '[ $RC = 0 ] && ! grep -q "^restart" $W/log'
mk; svc; run; printf '#!/bin/bash\nif then\n' >"$W/dev/app/helper.py"; push bad; git -C "$W/live" pull -q --ff-only; before=$(head_of); run
chk "manual pull of a bad file: checks run, alarm, state kept" '[ $RC = 1 ] && grep -q "ALARM.*syntax error" $W/log && [ "$(cat $W/state/deploy-last-commit.txt)" != "$before" ]'
# ---- #849: private fetch ref; guard; squash hint ----
# fake git in PATH: after deploy-main's own fetch, run $HOOK_CMD
mkwrap() {
  mkdir -p "$W/bin"; REALGIT=$(command -v git)
  cat >"$W/bin/git" <<EOS
#!/bin/bash
$REALGIT "\$@"; rc=\$?
case "\$*" in *refs/deploy-main/target*) [ -z "\${HOOK_CMD:-}" ] || eval "\$HOOK_CMD" ;; esac
exit \$rc
EOS
  chmod +x "$W/bin/git"
}
mk; mkwrap; echo n >"$W/dev/a.sh"; push two
G checkout -q -b pr; echo p >"$W/dev/pr.sh"; G add -A; G commit -qm prwork; G push -q origin pr; G checkout -q main
want=$(G rev-parse main)
OUT=$(PATH=$W/bin:$PATH HOOK_CMD='git fetch -q origin pr' "$S" 2>&1); RC=$?
chk "second fetch between: live ends at main, not the PR" '[ $RC = 0 ] && [ "$(head_of)" = "$want" ] && [ ! -e $W/live/pr.sh ]'
mk; mkwrap; echo n >"$W/dev/a.sh"; push two
G checkout -q -b pr; echo p >"$W/dev/pr.sh"; G add -A; G commit -qm prwork; G push -q origin pr; G checkout -q main
before=$(head_of); pr=$(G rev-parse pr); git -C "$W/live" fetch -q origin pr
OUT=$(PATH=$W/bin:$PATH HOOK_CMD="$REALGIT update-ref refs/deploy-main/target $pr" "$S" 2>&1); RC=$?
chk "guard: commit not on main -> alarm, not deployed" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "ALARM.*not on origin/main" $W/log'
# live HEAD = a PR commit that main later squashed (same tree)
mk; echo n >"$W/dev/a.sh"; G checkout -q -b pr; G add -A; G commit -qm prwork; G push -q origin pr
git -C "$W/live" fetch -q origin pr; git -C "$W/live" reset -q --hard origin/pr
G checkout -q main; echo n >"$W/dev/a.sh"; push "squash (#9)"; echo m >"$W/dev/m.sh"; push later
sq=$(G rev-parse HEAD~1); run
chk "squashed PR in live: alarm names the repair" '[ $RC = 1 ] && grep -q "ALARM.*same files as main commit $sq.*reset --keep $sq" $W/log'
mk; echo n >"$W/dev/a.sh"; push two; echo l >"$W/live/l.sh"; git -C "$W/live" add -A; git -C "$W/live" commit -qm local; run
chk "real local commit: plain alarm, no repair hint" '[ $RC = 1 ] && grep -q "ALARM.*local commits" $W/log && ! grep -q "reset --keep" $W/log'
# #862: stale index.lock
LK() { echo "$W/live/.git/index.lock"; }
mk; echo 2 >"$W/dev/a.sh"; push two; : >"$(LK)"; touch -d '2 hours ago' "$(LK)"; run
chk "stale lock: removed, logged, deployed" '[ ! -e "$(LK)" ] && grep -q "removed stale index.lock (age" $W/state/deploy-main.log && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && ! grep -q ALARM $W/log'
mk; echo 2 >"$W/dev/a.sh"; push two; before=$(head_of); : >"$(LK)"; touch -d '2 hours ago' "$(LK)"
sleep 30 8<"$(LK)" & hp=$!; run; kill $hp
chk "held lock: kept, quiet skip, no deploy" '[ -e "$(LK)" ] && [ $RC = 0 ] && [ -z "$OUT" ] && ! grep -q ALARM $W/log && [ "$(head_of)" = "$before" ]'
mk; echo 2 >"$W/dev/a.sh"; push two; before=$(head_of); : >"$(LK)"; run
chk "young lock: kept, quiet skip, no deploy" '[ -e "$(LK)" ] && [ $RC = 0 ] && [ -z "$OUT" ] && ! grep -q ALARM $W/log && [ "$(head_of)" = "$before" ]'
run; run
chk "3rd skipped run: alarm" '[ $RC = 1 ] && [ $(grep -c "^ALARM.*index.lock" $W/log) = 1 ]'
rm -f "$(LK)"; run
chk "lock gone: deploys, skip counter reset" '[ "$(head_of)" = "$(G rev-parse HEAD)" ] && [ ! -e $W/state/deploy-lock-skips.txt ]'
# ---- #888: worker bin copies re-sync when their source changes ----
# fake setup-worker-account: --list-sources prints one file; a run
# logs "SWA user RUN= SKIP_RULES=" (exit 1 for user "bad")
wk() {
  cat >"$W/swa" <<'EOS'
#!/bin/bash
[ "$1" = --list-sources ] && { echo src/rec.py; exit 0; }
echo "SWA $1 RUN=${RUN:-} SKIP=${SKIP_RULES:-}" >>"$W/log"
[ "$1" = slow ] && sleep 30
[ "$1" != bad ]
EOS
  printf '#!/bin/bash\necho "local c2 local"\necho "bad2 bad vps-x"\necho "vps9-ctl c9 vps9"\n' >"$W/wl"
  chmod +x "$W/swa" "$W/wl"
  export SWA_CMD=$W/swa WORKERS_CMD=$W/wl
  mkdir -p "$W/dev/src"; echo 1 >"$W/dev/src/rec.py"; push seed
  git -C "$W/live" pull -q origin main
}
mk; wk; echo 2 >"$W/dev/src/rec.py"; push change; run
chk "source changed: every worker re-synced" '[ $RC = 0 ] && [ $(grep -c "^SWA" $W/log) = 3 ] && grep -q "^SWA c2 RUN= SKIP=$" $W/log && grep -q "^SWA c9 RUN=.*login-remote-worker --run vps9 c9 SKIP=1" $W/log'
chk "one log line per worker, failure only warns" '[ $(grep -c "worker sync:" $W/state/deploy-main.log) = 3 ] && grep -q "WARN worker sync: bad@bad2 failed (exit 1)" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
chk "failed sync does not block the deploy" '[ "$(head_of)" = "$(G rev-parse HEAD)" ]'
mk; wk; echo 2 >"$W/dev/a.sh"; push other; run
chk "unrelated change: no worker re-synced" '[ $RC = 0 ] && ! grep -q "^SWA" $W/log && ! grep -q "worker sync" $W/state/deploy-main.log'
# a hung setup run is cut off by SYNC_TIMEOUT (#888)
mk; wk; printf '#!/bin/bash\necho "local slow local"\n' >"$W/wl"; echo 3 >"$W/dev/src/rec.py"; push hang
SYNC_TIMEOUT=1 run
chk "hung sync: deploy finishes, timeout logged" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && grep -q "WARN worker sync: slow@local timed out after 1s" $W/state/deploy-main.log'
# a merge touching modules/comms-app/ runs the UX walk check (#961)
printf '#!/bin/bash\necho "UXW $*" >>"$W/log"\n' >"$T/uxw"; chmod +x "$T/uxw"
export UX_WALK_CMD=$T/uxw
mk; mkdir -p "$W/dev/modules/comms-app"; echo 1 >"$W/dev/modules/comms-app/x.js"; push ui; run
chk "comms-app changed: ux-walk --deploy-check runs" '[ $RC = 0 ] && grep -q "^UXW --deploy-check$" $W/log'
mk; echo 2 >"$W/dev/a.sh"; push notui; run
chk "other change: ux-walk check not run" '[ $RC = 0 ] && ! grep -q "^UXW" $W/log'
printf '#!/bin/bash\nexit 1\n' >"$T/uxw"
mk; mkdir -p "$W/dev/modules/comms-app"; echo 1 >"$W/dev/modules/comms-app/x.js"; push ui2; run
chk "failing ux-walk check: warns, deploy stays" '[ $RC = 0 ] && grep -q "WARN ux-walk" $W/state/deploy-main.log && [ "$(head_of)" = "$(G rev-parse HEAD)" ]'
unset UX_WALK_CMD
# #1131: vps-builder roles: fleet deploy text, never a gsu plan
mk; mkdir -p "$W/dev/modules/vps-builder/roles/vps_log_cert/tasks"
echo x >"$W/dev/modules/vps-builder/roles/vps_log_cert/tasks/main.yml"
push "#1112 role"; run
chk "fleet role only: fleet note on the card, no gsu text" 'grep -q "^NOTE 1112 :: .*next fleet deploy" $W/log && grep -q "Covers: #1112" $W/log && ! grep -qi "gsu plan" $W/log'
mk; mkdir -p "$W/dev/modules/hardening"; echo x >"$W/dev/modules/hardening/x.sh"; push "#1113 hard"; run
chk "hardening only: gsu text, no fleet text" 'grep -q "^NOTE 1113" $W/log && grep -q "gsu plan" $W/log && ! grep -q "fleet deploy" $W/log'
mk; mkdir -p "$W/dev/modules/hardening" "$W/dev/modules/vps-builder/roles/r"
echo x >"$W/dev/modules/hardening/x.sh"; echo x >"$W/dev/modules/vps-builder/roles/r/m.yml"; push "#1114 both"; run
chk "both kinds: both lines, files in the right one" '[ $(grep -c "^NOTE 1114" $W/log) = 2 ] && grep -q "gsu plan" $W/log && grep -q "next fleet deploy" $W/log && ! grep -A2 "gsu plan" $W/log | grep -q "roles/r/m.yml"'
mk; mkdir -p "$W/dev/modules/vps-builder/roles/r"; echo x >"$W/dev/modules/vps-builder/roles/r/m.yml"; push nosubject; run
chk "fleet role, no #N: a Needs fleet deploy card" 'grep -q "^CARD Needs fleet deploy" $W/log && ! grep -q "Needs gsu" $W/log'
# #1144: installer-made units follow the installer
GI=modules/claude/gsu-run
ri() { # live tree has the real installers; unit installed, stale path
  mk; mkdir -p "$W/dev/$GI" "$W/shim"
  cp "$D/$GI/install-sudo-audit-github-record.sh" "$D/$GI/unit-installers.list" "$W/dev/$GI/"
  echo x >"$W/dev/$GI/post-sudo-audits-to-github.sh"; push inst; run
  U=$W/units/claude-sudo-audit-post.service
  printf '[Service]\nExecStart=/bin/sh /old/dir/post-sudo-audits-to-github.sh\n' >"$U"
  : >"$W/log"
}
ri; echo '# rename' >>"$W/dev/$GI/install-sudo-audit-github-record.sh"; push ren; run
chk "installer changed: unit gets the new path" 'grep -q "$W/live/$GI/post-sudo-audits-to-github.sh" $U && grep -q daemon-reload $W/log'
ri; echo y >"$W/dev/b.txt"; push other; run
chk "installer not in diff: unit untouched" 'grep -q /old/dir $U'
ri; printf "#!/bin/sh\n" >"$W/shim/gh"; chmod +x "$W/shim/gh"
echo '# rename' >>"$W/dev/$GI/install-sudo-audit-github-record.sh"; push ren; OUT=$(PATH=$W/shim:$PATH "$S" 2>&1)
chk "shim dir first on PATH: not in the unit" '! grep -q "$W/shim" $U && grep -q "^Environment=PATH=" $U'
ri; rm "$U"; echo '# rename' >>"$W/dev/$GI/install-sudo-audit-github-record.sh"; push ren; run
chk "unit not installed: not created" '[ ! -e "$U" ]'
# #1505: a unit new in the commit is installed by the installer that names it
nu() { # new unit nu-new.timer + service, an installer for it, an installed old unit
  mk; mkdir -p "$W/dev/modules/m"
  printf '[Timer]\n' >"$W/dev/modules/m/nu-new.timer"; printf '[Service]\n' >"$W/dev/modules/m/nu-new.service"
  printf '#!/bin/sh\n# deploy-rerun: run\nfor e in service timer; do cp "$(dirname "$0")/nu-new.$e" "$UNIT_DIR/"; done\nsystemctl_enable=1\necho ran >>"$W/installer-ran"\n' >"$W/dev/modules/m/install-nu.sh"
}
nu; mkdir -p "$W/dev/modules/m/tests"; printf '#!/bin/sh\n# nu-new\necho t >>"%s/test-ran"\n' "$W" >"$W/dev/modules/m/tests/test_install_nu.sh"; printf '#!/bin/sh\n# nu-new\necho v >>"%s/test-ran"\n' "$W" >"$W/dev/modules/m/verify-install.sh"
push "#1505 add unit"; run
chk "1505: a tests/test_install_x.sh or a verify-install.sh naming the stem is not run" '[ ! -e $W/test-ran ]'
chk "1505: new unit installed by its installer" '[ -e $W/units/nu-new.timer ] && [ -e $W/units/nu-new.service ] && [ "$(wc -l <$W/installer-ran)" = 1 ]'
chk "1505: one log line per new unit" '[ "$(grep -c "installed new unit nu-new" $W/state/deploy-main.log)" = 2 ]'
chk "1505: existing unit untouched" 'grep -qx old $W/units/u.service'
nu; echo x >"$W/dev/modules/m/nu-new.service"; cp "$W/dev/modules/m/nu-new.timer" "$W/dev/modules/m/nu-new.service" "$W/units/"; push "#1505 unit already installed"; run
chk "1505: unit already installed: installer not run" '[ ! -e $W/installer-ran ]'
mk; echo x >"$W/dev/a.sh"; push "#1505 no unit"; run
chk "1505: no new unit: no installer, no log line" '[ ! -e $W/installer-ran ] && ! grep -q "installed new unit" $W/state/deploy-main.log'
nu; printf '#!/bin/sh\n# deploy-rerun: run\n# nu-new\nexit 3\n' >"$W/dev/modules/m/install-nu.sh"; push "#1505 bad installer"; run
chk "1505: failing installer only warns" '[ $RC = 0 ] && grep -q "WARN installer modules/m/install-nu.sh failed" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
# #1987: the new-unit call site passes the marker ARGS, never "install"
nu; printf '#!/bin/sh\n# deploy-rerun: run\n# nu-new\necho "args $*" >>"%s/nu-args"\n' "$W" >"$W/dev/modules/m/install-nu.sh"; push "#1987 no args"; run
chk "1987 a: new-unit installer gets no argument" 'grep -qx "args " $W/nu-args'
nu; printf '#!/bin/sh\n# deploy-rerun: run X Y\n# nu-new\necho "args $*" >>"%s/nu-args"\n' "$W" >"$W/dev/modules/m/install-nu.sh"; push "#1987 args"; run
chk "1987 b: new-unit installer gets marker ARGS" 'grep -qx "args X Y" $W/nu-args'
# #1886: a changed installer is re-run once; opt-out, unchanged, failing
ri2() { # $1 = installer body line; base commit has the installer
  mk; mkdir -p "$W/dev/modules/m"
  printf '#!/bin/sh\n%s\necho "ran $*" >>"%s/rerun-ran"\n' "$1" "$W" >"$W/dev/modules/m/install-rr.sh"
  push "#1886 base installer"; run; rm -f "$W/rerun-ran"
}
ri2 '# deploy-rerun: run'; echo '# upgrade step' >>"$W/dev/modules/m/install-rr.sh"; push "#1886 change installer"; run
chk "1886 a: changed installer runs once, logged" '[ "$(wc -l <$W/rerun-ran)" = 1 ] && grep -q "re-ran installer modules/m/install-rr.sh (changed in commit)" $W/state/deploy-main.log'
ri2 '# deploy-rerun: run'; echo x >"$W/dev/a.sh"; push "#1886 other file"; run
chk "1886 b: unchanged installer does not run" '[ ! -e $W/rerun-ran ]'
ri2 '# deploy-rerun: run'; echo '# step' >>"$W/dev/modules/m/install-rr.sh"; push "#1900 no args"; run
chk "1900 a: marker 'run' passes no argument" 'grep -qx "ran " $W/rerun-ran'
ri2 '# deploy-rerun: run --dry-run X'; echo '# step' >>"$W/dev/modules/m/install-rr.sh"; push "#1900 args"; run
chk "1900 b: marker args are passed, not install" 'grep -qx "ran --dry-run X" $W/rerun-ran'
ri2 '# no marker'; echo '# step' >>"$W/dev/modules/m/install-rr.sh"; push "#1900 unmarked"; run
chk "1900 c: unmarked installer is not run" '[ ! -e $W/rerun-ran ]'
ri2 '# deploy-rerun: no'; echo '# step' >>"$W/dev/modules/m/install-rr.sh"; push "#1886 opted out"; run
chk "1886 c: opted-out installer does not run" '[ ! -e $W/rerun-ran ] && ! grep -q "re-ran installer" $W/state/deploy-main.log'
mk; mkdir -p "$W/dev/modules/m"; printf '#!/bin/sh\n# nu-new\n:\n' >"$W/dev/modules/m/install-nu.sh"; push "#1886 base nu"; run
printf '[Timer]\n' >"$W/dev/modules/m/nu-new.timer"; printf '[Service]\n' >"$W/dev/modules/m/nu-new.service"
printf '#!/bin/sh\n# deploy-rerun: run\n# nu-new\nfor e in service timer; do cp "$(dirname "$0")/nu-new.$e" "$UNIT_DIR/"; done\necho ran >>"%s/installer-ran"\n' "$W" >"$W/dev/modules/m/install-nu.sh"
push "#1886 add unit and change installer"; run
chk "1886 d: installer run by install_new_units is not run twice" '[ "$(wc -l <$W/installer-ran)" = 1 ] && ! grep -q "re-ran installer modules/m/install-nu.sh" $W/state/deploy-main.log'
ri2 ':'; printf '#!/bin/sh\n# deploy-rerun: run\nexit 3\n' >"$W/dev/modules/m/install-rr.sh"; push "#1886 failing"; run
chk "1886 e: failing re-run only warns, deploy succeeds" '[ $RC = 0 ] && grep -q "WARN re-run of installer modules/m/install-rr.sh failed" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
# #4103: stale copy (--check-copies fails) is re-run; current copy is not
sc4() { # $1 = --check-copies exit code
  ri2 ':'; printf '#!/bin/sh\n# installed-copies: --check-copies\n# deploy-rerun: run\ncase "$1" in --check-copies) exit %s;; esac\necho "ran $*" >>"%s/rerun-ran"\n' "$1" "$W" >"$W/dev/modules/m/install-rr.sh"
  push "#4103 installer"; run; rm -f "$W/rerun-ran"; echo x >"$W/dev/a.sh"; push "#4103 other"; run
}
sc4 1
chk "4103 a: stale copy re-runs the installer, logged" 'grep -qx "ran " $W/rerun-ran && grep -q "refreshed stale copy via installer modules/m/install-rr.sh" $W/state/deploy-main.log'
sc4 0
chk "4103 b: current copy does not re-run" '[ ! -e $W/rerun-ran ]'
# #1513: a check fails after the install: the new unit is removed
nu; echo 'if then' >"$W/dev/a.sh"; push "#1513 new unit + bad syntax"; run
chk "1513: new unit installed, check failed: rc 1, rolled back" '[ $RC = 1 ] && grep -q "ALARM.*rolled back" $W/log'
chk "1513: rollback removed the new unit files" '[ ! -e $W/units/nu-new.timer ] && [ ! -e $W/units/nu-new.service ]'
chk "1513: rollback disabled it and reloaded" 'grep -q "disable --now nu-new.timer" $W/log && grep -q "disable --now nu-new.service" $W/log && grep -q "rollback removed new units" $W/state/deploy-main.log'
chk "1513: old unit kept" 'grep -qx old $W/units/u.service'
# #1249: re-render prints no "unbound variable" and leaves no temp dir
ri; mkdir "$W/tmp"; echo '# rename' >>"$W/dev/$GI/install-sudo-audit-github-record.sh"; push ren; OUT=$(TMPDIR=$W/tmp "$S" 2>&1); RC=$?
chk "1249: re-render: no unbound variable, rc 0, no temp dir left" '! grep -q "unbound variable" <<<"$OUT" && [ $RC = 0 ] && grep -q "$W/live/$GI/post-sudo-audits-to-github.sh" $U && [ -z "$(ls -A $W/tmp)" ]'
unset SWA_CMD WORKERS_CMD
# #1139 step 7d: live checks get LAST NEW; a failure only warns
printf '#!/bin/bash\necho "LCK $1 $2" >>"$W/log"; exit 1\n' >"$T/lck"; chmod +x "$T/lck"
export LIVE_CHECK_CMD=$T/lck
mk; echo 'echo hi' >"$W/dev/a.sh"; prev=$(G rev-parse HEAD); push lc; run
chk "7d: live check gets old and new commit" 'grep -q "^LCK $prev $(G rev-parse HEAD)" $W/log'
chk "7d: failed live check warns, deploy stays" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && grep -q "WARN live check failed" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
unset LIVE_CHECK_CMD
# #1216 step 7e: after-deploy lines get LAST NEW and STATE_DIR; a failure only warns
printf '#!/bin/bash\necho "ADP $1 $2 $STATE_DIR" >>"$W/log"; exit 1\n' >"$T/adp"; chmod +x "$T/adp"
export AFTER_DEPLOY_CMD=$T/adp
mk; echo 'echo hi' >"$W/dev/a.sh"; prev=$(G rev-parse HEAD); push ad; run
chk "7e: after-deploy gets old, new commit and state dir" 'grep -q "^ADP $prev $(G rev-parse HEAD) $W/state" $W/log'
chk "7e: failed after-deploy warns, deploy stays" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && grep -q "WARN after-deploy failed" $W/state/deploy-main.log && ! grep -q ALARM $W/log'
unset AFTER_DEPLOY_CMD
# #4682 step 7i: the guard check runs after a deploy; a failure only warns
printf '#!/bin/bash\necho "EMG ran" >>"$W/log"; exit 1\n' >"$T/emg"; chmod +x "$T/emg"
export ENSURE_GUARD_CMD=$T/emg
mk; echo 'echo hi' >"$W/dev/a.sh"; push eg; run
chk "7i: guard check runs after deploy" 'grep -q "^EMG ran" $W/log'
chk "7i: failed guard check warns, deploy stays" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && grep -q "WARN manager hand-work guard missing" $W/state/deploy-main.log'
unset ENSURE_GUARD_CMD
# #2574 step 7g: a unit listed in retired-units.d is retired at deploy
mk; RD=modules/claude/continuous-work; mkdir -p "$W/dev/$RD/retired-units.d"
cp "$D/$RD/retire-units.sh" "$W/dev/$RD/"
echo 'oldu cleanups.timer 9' >"$W/dev/$RD/retired-units.d/oldu"
echo '[Timer]' >"$W/units/oldu.timer"; push ru; run
chk "7g: listed unit retired and logged" '[ ! -e $W/units/oldu.timer ] && grep -q "oldu retired (#9)" $W/state/deploy-main.log && grep -q "disable --now oldu.timer" $W/log'
# #1207: the card note via gh carries a speaker tag the readers accept
mk; mkdir -p "$W/bin" "$W/dev/modules/claude/gsu-run"
printf '#!/bin/bash\nprintf "GH %%s\\n" "$*" >>"$W/log"\n' >"$W/bin/gh"; chmod +x "$W/bin/gh"
echo x >"$W/dev/modules/claude/gsu-run/g.sh"; push "#88 gsu step"
OUT=$(env -u NOTE_CMD CARD_REPO=o/board PATH="$W/bin:$PATH" "$S" 2>&1)
chk "1207: note via gh starts with [L4 deploy-main] " 'grep -q -- "^GH issue comment 88 -R o/board --body \[L4 deploy-main\] " $W/log'
chk "1207: secretary ours() accepts the note" 'python3 -I -c "
import sys,importlib.machinery as m,importlib.util as u
l=m.SourceFileLoader(\"sec\",sys.argv[1]); sp=u.spec_from_loader(\"sec\",l); x=u.module_from_spec(sp); l.exec_module(x)
sys.exit(0 if x.ours(sys.argv[2]) and not x.ours(\"[L4] Merged\") else 1)" "$D/tools/secretary" "[L4 deploy-main] Merged to main"'
# #2088: a failed daemon-reload is retried; only 3 failures reject
rl() { # N: the fake systemctl fails daemon-reload N times
  mk; echo "$1" >"$W/reload-fail"; export RELOAD_WAIT=0
  sed -i 's|^case "\$1" in|case "$1" in\n  daemon-reload) n=$(cat "$W/reload-fail"); if [ "$n" -gt 0 ]; then echo $((n-1)) >"$W/reload-fail"; exit 1; fi ;;|' "$W/sysctl"
  echo 'echo hi' >"$W/dev/a.sh"; echo '[Service]
x=1' >"$W/dev/u.service"; push "#2088 unit change"; run
}
rl 2
chk "2088 a: two failed reloads, third works: deployed, no alarm" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ] && ! grep -q ^ALARM $W/log'
rl 9
chk "2088 b: reload always fails: rolled back and rejected" '[ $RC = 1 ] && grep -q "ALARM.*unit install failed; rolled back" $W/log && grep -q "daemon-reload failed 3 times" $W/state/deploy-main.log'
unset RELOAD_WAIT
echo "passed $P, failed $F"; [ $F = 0 ]
