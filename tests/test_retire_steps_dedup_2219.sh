#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #2219: retire_steps in tools/approval-queue opens no new retire PR
# for a card an open retire PR covers; gh failing opens none (fail
# closed). Fake repo and origin; fake gh (LIST = pr list output).
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
cat > "$T/gh" <<'SH'
#!/bin/sh
echo "gh $*" >> "$T/calls"
if [ "$1 $2" = "pr list" ]; then
  [ "$LIST" = FAIL ] && exit 1
  printf '%s\n' "$LIST"
fi
SH
chmod +x "$T/gh"
export T APPROVAL_QUEUE_TEST=1 REF=origin/main GH=$T/gh REPO=OWNER/NAME
run() {  # $1 = fake pr list output; sets $err, $calls, $br
  R=$T/repo; rm -rf "$R" "$T/o.git" "$T/calls"; mkdir -p "$R/wiki/queue"
  echo '# s' > "$R/wiki/queue/247.steps"
  git init -q --bare "$T/o.git"
  git -C "$R" init -q -b main
  git -C "$R" remote add origin "$T/o.git"
  git -C "$R" add -A; git -C "$R" commit -qm base
  git -C "$R" push -q origin HEAD:main; git -C "$R" fetch -q
  err=$(LIST=$1 REPO_DIR=$R python3 -I - "$Q" 2>&1 >/dev/null <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([247])
PY
)
  calls=$(cat "$T/calls" 2>/dev/null)
  br=$(git -C "$T/o.git" branch --list "retire-steps-*" | tr -d " *")
}
run '[{"number":50,"headRefName":"retire-steps-1915-247-20261222142900"}]'
ok "covered: no push" '[ -z "$br" ]'
ok "covered: no pr create" '! grep -q "pr create" <<<"$calls"'
ok "covered: stderr line" 'grep -qx "#247 retire PR already open: PR 50" <<<"$err"'
run '[{"number":51,"headRefName":"retire-steps-2470-20261222142900"},{"number":52,"headRefName":"claude2/247-x"}]'
ok "2470 does not cover 247: pushed" '[ -n "$br" ]'
ok "2470 does not cover 247: pr create" 'grep -q "pr create" <<<"$calls"'
run FAIL
ok "gh fails: no push" '[ -z "$br" ]'
ok "gh fails: no pr create" '! grep -q "pr create" <<<"$calls"'
ok "gh fails: stderr line" 'grep -q "gh pr list failed" <<<"$err"'
run '[]'
ok "no open PR: one branch" '[ "$(wc -l <<<"$br")" = 1 ] && [ -n "$br" ]'
ok "no open PR: one pr create" '[ "$(grep -c "pr create" <<<"$calls")" = 1 ]'
if [ $fails = 0 ]; then echo "PASS: test_retire_steps_dedup_2219"; else echo "FAILED: $fails"; exit 1; fi
