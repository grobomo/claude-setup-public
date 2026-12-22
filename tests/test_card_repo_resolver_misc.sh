#!/bin/bash
# B9b (#1692): audit-manager-day, deploy-main, file-ux-walk-card and
# write-qa-notes take card repos from tools/board_repo.py. Each is run
# with a split (MANAGER_REPO set) and a single repo, with a fake gh
# that logs. Usage: bash tests/test_card_repo_resolver_misc.sh
# shellcheck disable=SC2016,SC2034,SC2086  # eval strings; vars read there
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      log: $(cat "$T/log" 2>/dev/null)"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
unset REPO MANAGER_REPO CARD_REPO NEW_CARD_REPO CARD_CMD NOTE_CMD
mkdir -p "$T/bin"
printf '#!/bin/bash\necho "GH $*" >>"$T/log"\nif [ "$1 $2" = "api user" ]; then echo mgr; fi\necho "[]"\n' >"$T/bin/gh"
chmod +x "$T/bin/gh"
export T PATH="$T/bin:$PATH"
printf 'REPO=o/work\nPUBLIC_REPO=o/code\n' >"$T/single.env"
printf 'REPO=o/work\nPUBLIC_REPO=o/code\nMANAGER_REPO=o/mgr\n' >"$T/split.env"

# --- file-ux-walk-card: lists open manager cards in the manager repo
mkux() { rm -rf "$T/ux"; mkdir -p "$T/ux/r" "$T/ux/s"; git init -q -b main "$T/ux/r"
  git -C "$T/ux/r" commit -q --allow-empty -m base; : >"$T/log"; }
for v in split single; do
  mkux; BOARD_CONFIG=$T/$v.env REPO_DIR=$T/ux/r STATE_DIR=$T/ux/s "$D/tools/file-ux-walk-card" --weekly --dry-run >/dev/null 2>&1
  want=o/mgr; [ $v = single ] && want=o/work
  chk "file-ux-walk-card $v: open cards listed in $want" 'grep -q "^GH issue list -R $want --label manager" $T/log'
done

# --- audit-manager-day: manager comments and events from the manager repo
for v in split single; do
  : >"$T/log"
  BOARD_CONFIG=$T/$v.env STATE_DIR=$T/st MANAGER_LOGIN=mgr CLAUDE_BIN=/bin/false \
    "$D/tools/audit-manager-day" --out "$T/aud" --date 2026-01-01 >/dev/null 2>&1
  want=o/mgr; [ $v = single ] && want=o/work
  chk "audit-manager-day $v: comments and events from $want" 'grep -q "repos/$want/issues/comments" $T/log && grep -q "repos/$want/issues/events" $T/log'
  chk "audit-manager-day $v: PRs still from the code repo" 'grep -q "pr list -R o/code" $T/log'
done

# --- write-qa-notes: worker-card reads stay in the worker repo (py test)
OUT=$(python3 -I "$D/tests/test_write_qa_notes.py" -k test_cards_read_in_worker_repo_with_split 2>&1)
chk "write-qa-notes split: cards read from the worker repo" '[ $? = 0 ] && echo "$OUT" | grep -q "^OK"'

# --- deploy-main: notes on named cards -> worker repo, new card -> manager repo
G() { git -C "$W/dev" "$@"; }
mkdm() {
  W=$T/w; rm -rf "$W"; mkdir -p "$W/units" "$W/state"
  git init -q -b main "$W/seed"
  (cd "$W/seed" && echo a >a.sh && git add -A && git commit -qm one && git clone -q --bare . "$W/remote.git")
  git clone -q "$W/remote.git" "$W/live"; git clone -q "$W/remote.git" "$W/dev"
  printf '#!/bin/bash\n:\n' >"$W/sysctl"; chmod +x "$W/sysctl"
  mkdir -p "$W/dev/modules/claude/gsu-run"; echo x >"$W/dev/modules/claude/gsu-run/g.sh"
  G add -A; G commit -qm "#88 gsu step"; G push -q origin main
}
dm() { env XDG_STATE_HOME=$T/xdg LIVE=$W/live REMOTE=origin STATE_DIR=$W/state UNIT_DIR=$W/units \
  SYSTEMCTL=$W/sysctl HEAL_CMD=/bin/true ALARM_CMD=/bin/true HEALTH_CMD= BOARD_ENV=$T/$1.env BOARD_CONFIG=$T/$1.env \
  "$D/tools/deploy-main" >/dev/null 2>&1; }
for v in split single; do
  mkdm; : >"$T/log"; dm $v
  chk "deploy-main $v: note on card 88 in o/work" 'grep -q "^GH issue comment 88 -R o/work " $T/log'
  chk "deploy-main $v: no new card made for a named card" '! grep -q "^GH issue create -R o/mgr" $T/log'
done
# a gsu step with no named card opens a card: manager repo
mkdm; G commit -q --amend -m "gsu step"; G push -qf origin main; : >"$T/log"; dm split
chk "deploy-main split: new card in o/mgr" 'grep -q "^GH issue create -R o/mgr " $T/log'
mkdm; G commit -q --amend -m "gsu step"; G push -qf origin main; : >"$T/log"; dm single
chk "deploy-main single: new card in o/work" 'grep -q "^GH issue create -R o/work " $T/log'
echo "passed $P, failed $F"; [ $F = 0 ]
