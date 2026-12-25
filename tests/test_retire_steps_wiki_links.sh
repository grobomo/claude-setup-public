#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #2916: retire_steps in tools/approval-queue rewrites wiki links to
# wiki/queue/N.steps into plain text, so check-wiki-links.py passes
# on the retire branch. Fake repo and origin; fake gh.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
R=$T/repo; mkdir -p "$R/wiki/queue" "$R/wiki/howto"
g() { git -C "$R" "$@"; }
echo '# s' > "$R/wiki/queue/7.steps"; echo '# s' > "$R/wiki/queue/17.steps"
printf '# Index\n- [p](howto/p.md)\n' > "$R/wiki/README.md"
printf '# P\nSee [wiki/queue/7.steps](../queue/7.steps) and [x](../queue/7.steps#a).\nKeep [17](../queue/17.steps).\n' > "$R/wiki/howto/p.md"
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
printf '#!/bin/sh\n[ "$1 $2" = "pr list" ] && echo "[]"\nexit 0\n' > "$T/gh"; chmod +x "$T/gh"
export APPROVAL_QUEUE_TEST=1 REPO_DIR=$R REF=origin/main GH=$T/gh REPO=OWNER/NAME
python3 -I - "$Q" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m); m.retire_steps([7])
PY
B=$(git -C "$T/o.git" branch --list "retire-steps-7-*" | tr -d " *" | head -1)
ok "a retire branch was pushed" '[ -n "$B" ]'
git clone -q -b "$B" "$T/o.git" "$T/res"
P=$T/res/wiki/howto/p.md
ok "7.steps removed" '[ ! -e "$T/res/wiki/queue/7.steps" ]'
ok "links to 7.steps are plain text" '[ "$(grep -c "wiki/queue/7.steps (retired)" "$P")" = 1 ] && grep -q "and wiki/queue/7.steps (retired)\." "$P" && ! grep -q "(../queue/7.steps" "$P"'
ok "link to 17.steps kept" 'grep -q "\[17\](../queue/17.steps)" "$P"'
ok "check-wiki-links passes on the result" 'python3 -I "$D/tools/check-wiki-links.py" "$T/res/wiki" >/dev/null'
if [ $fails = 0 ]; then echo "PASS: test_retire_steps_wiki_links"; else echo "FAILED: $fails"; exit 1; fi
