#!/bin/bash
# shellcheck disable=SC2015,SC2016
# Tests for #2253: answer-flag --done gates only the caller's
# REASON, not its own "done, no change:" / "Answer to your FLAG:"
# prefixes. A fake check-claims hook records the judged text and
# refuses the prefix or an unbacked "fixed" line.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/tmp"; export TMPDIR=$T/tmp
L=$T/log; J=$T/judged
cat >"$T/sec" <<S2
#!/bin/bash
a="\$*"; echo "\${a/ --prefix / }" >>$L
S2
printf '#!/bin/bash\necho "board $1" >>%s\n' "$L" >"$T/brd"
cat >"$T/hook" <<H2
#!/bin/bash
cat "\$1" >"$J"
grep -q 'done, no change' "\$1" && exit 1
grep -q 'Answer to your FLAG' "\$1" && exit 1
grep -q '^fixed' "\$1" && ! grep -q '^Evidence:' "\$1" && exit 1
exit 0
H2
chmod +x "$T/sec" "$T/brd" "$T/hook"
: >"$T/flags"; echo "1. open" >"$T/steps"
export REPO=own/board SECRETARY=$T/sec ROUTE_FLAGS=$T/flags
export BOARD_VERIFY_CMD=$T/brd CLAIM_GATE_HOOK=$T/hook
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
WHY=$(printf '> quoted line\nfixed in main\nEvidence: tools/answer-flag:1')
rm -f "$L"
if "$H/tools/answer-flag" 5 --done "$WHY" --test "$T/steps" \
   >/dev/null 2>&1; then ok "quoted lines + evidence pass"
else no "quoted lines + evidence refused"; fi
# #4581: the gate blanks "> " quoted lines (a space and the line break stay) before the hook judges the text; exact compare
[ "$(cat "$J" 2>/dev/null)" = "$(printf ' \nfixed in main\nEvidence: tools/answer-flag:1')" ] \
  && ok "gate judged only REASON" || no "judged [$(cat "$J" 2>/dev/null)]"
grep -q 'Answer to your FLAG: done, no change: > quoted' "$L" \
  && ok "posted reply keeps the prefix" || no "prefix lost"
rm -f "$L"
"$H/tools/answer-flag" 5 --done "fixed it" --test "$T/steps" \
  >/dev/null 2>&1 && no "unbacked claim passed" \
  || ok "unbacked claim in REASON fails"
[ ! -s "$L" ] && ok "refused: nothing posted" || no "posted"
# #2481: the REAL secretary say, hook refuses any "done, no change"
sed -n '/^cat > "\$T\/gh" <<.G.$/,/^G$/p' "$H/tests/test_secretary_say.sh" \
  | sed '1d;$d' >"$T/gh"
chmod +x "$T/gh"
S=$T/s.db; export GH=$T/gh POSTS=$T/posts SECRETARY_DB=$S LINK_REPO=''
export CLAUDE_AGENT=claude BOARD_CMD= ; : >"$POSTS"
unset SECRETARY
body() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT body FROM outbox ORDER BY rowid DESC LIMIT 1").fetchone()[0])' "$S"; }
rm -f "$L"
"$H/tools/answer-flag" 5 --done "nothing to do here" --test "$T/steps" \
  >"$T/out" 2>&1 && ok "real say: --done posts" || { no "real say refused"; cat "$T/out"; }
body | grep -q 'Answer to your FLAG: done, no change: nothing to do' \
  && ok "real say: comment starts with the prefix" || no "no prefix: $(body)"
"$H/tools/secretary" say o/r#9 --prefix "done, no change:" "x" >/dev/null 2>&1 \
  && no "prefix off the list passed" || ok "prefix off the list refused"
"$H/tools/secretary" say o/r#9 "done, no change: mine" >/dev/null 2>&1 \
  && no "caller text with the prefix passed the gate" \
  || ok "caller's own text is still judged"
exit $fail
