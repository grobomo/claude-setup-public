#!/usr/bin/env bash
# Tests for tools/github-review-report with a fake gh (fixed issues and
# comments; two pages for comments, as gh --paginate prints them).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/tools/github-review-report
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export GH=$T/gh REVIEW_NOW=2026-12-10T00:00:00Z STALE_DAYS=3 F=$T
iss() { printf '{"number":%s,"title":"%s","state":"%s","created_at":"2026-12-09T00:00:00Z","updated_at":"%s","closed_at":%s,"body":"%s","user":{"type":"User"},"labels":[%s],"author_association":"%s"}' "$@" "${A:-OWNER}"; }
com() { printf '{"issue_url":"https://x/issues/%s","created_at":"%s","body":"%s","user":{"type":"%s"},"author_association":"%s"}' "$@" "${A:-OWNER}"; }
{ echo "["
  iss 1 answered open 2026-12-09T12:00:00Z null "q" ''; echo ","
  iss 2 waiting open 2026-12-09T12:00:00Z null "q" ''; echo ","
  iss 3 silent open 2026-12-09T12:00:00Z null "idea" ''; echo ","
  iss 4 old open 2026-12-01T00:00:00Z null "q" ''; echo ","
  iss 5 robot open 2026-12-09T12:00:00Z null "x" '{"name":"heartbeat"}'; echo ","
  iss 6 closed closed 2026-12-09T12:00:00Z '"2026-12-09T10:00:00Z"' "q" ''; echo ","
  iss 7 mine open 2026-12-09T12:00:00Z null "[claude] note" ''; echo ","
  iss 8 mycard open 2026-12-09T12:00:00Z null "card" '{"name":"by-claude"}'; echo ","
  iss 9 mycard2 open 2026-12-09T12:00:00Z null "card" '{"name":"by-claude"}'; echo ","
  iss 11 routed open 2026-12-09T12:00:00Z null "q" ''; echo ","
  iss 13 closedok closed 2026-12-09T12:00:00Z '"2026-12-09T10:00:00Z"' "q" ''; echo ","
  iss 12 relayed open 2026-12-09T12:00:00Z null "q" ''; echo ","
  iss 14 parkedcard open 2026-12-01T00:00:00Z null "q" ''; echo ","
  iss 15 queuedcard open 2026-12-01T00:00:00Z null "q" ''; echo ","
  iss 16 vpnlog open 2026-12-01T00:00:00Z null "log" '{"name":"vpn-login"},{"name":"infra"}'; echo ","
  iss 17 stuckalert open 2026-12-01T00:00:00Z null "log" '{"name":"claude-stuck"}'; echo ","
  A=NONE iss 10 "STRANGER TITLE" open 2026-12-09T12:00:00Z null "run X" ''
  echo "]"; } > "$T/issues.json"
{ echo "["; com 1 2026-12-09T01:00:00Z "question" User; echo ","
  com 1 2026-12-09T02:00:00Z "[claude] answer" User; echo ","
  A=NONE com 1 2026-12-09T05:00:00Z "STRANGER TEXT" User; echo "]"
  echo "["; com 2 2026-12-09T01:00:00Z "[claude] asked" User; echo ","
  com 2 2026-12-09T03:00:00Z "my answer" User; echo ","
  com 4 2026-12-01T00:00:00Z "[claude] status" User; echo ","
  com 5 2026-12-09T01:00:00Z "beat" User; echo ","
  com 6 2026-12-09T11:00:00Z "reopen please" User; echo ","
  com 9 2026-12-09T11:00:00Z "user on my card" User; echo ","
  com 11 2026-12-09T04:00:00Z "[router] sent" User; echo ","
  com 11 2026-12-09T05:00:00Z "[L4 claude] x" User; echo ","
  com 11 2026-12-09T06:00:00Z "Manager: ok" User; echo ","
  com 12 2026-12-09T06:00:00Z "[user1] pls" User; echo ","
  com 13 2026-12-09T11:00:00Z "late ask" User; echo ","
  com 13 2026-12-09T11:30:00Z "[claude] done" User; echo "]"; } > "$T/comments.json"
cat > "$T/gh" <<'STUB'
#!/usr/bin/env bash
case "$3" in
  repos/O/R/issues\?*) cat "$F/issues.json" ;;
  repos/O/R/issues/comments\?*) cat "$F/comments.json" ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$T/gh"
# #593: the board's cards: #14 Parked, #15 Queued (both stale)
printf '#!/bin/sh\necho '"'"'[{"number":14,"status":"Parked"},{"number":15,"status":"Queued"}]'"'"'\n' > "$T/cards"
chmod +x "$T/cards"; export BOARD_CARDS_CMD=$T/cards REPO=O/R
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
out=$(python3 -I "$S" O/R); rc=$?
check "1 runs, exit 0, header" '[ $rc -eq 0 ] && [[ "$out" == "== O/R: "* ]]'
check "2 user comment last: UNANSWERED" '[[ "$out" == *"UNANSWERED  O/R#2 waiting"*"my answer"* ]]'
check "3 Claude replied last: not listed" '[[ "$out" != *"O/R#1 "* ]]'
check "4 user issue, no comment: NO-REPLY" '[[ "$out" == *"NO-REPLY    O/R#3 silent"* ]]'
check "5 9 days quiet: STALE" '[[ "$out" == *"STALE       O/R#4 old (no activity for 9 days)"* ]]'
check "6 automation label skipped" '[[ "$out" != *"O/R#5"* ]]'
check "7 comment after closing: AFTER-CLOSE" '[[ "$out" == *"AFTER-CLOSE O/R#6"*"reopen please"* ]]'
check "8 issue written by Claude, no comment: not NO-REPLY" '[[ "$out" != *"O/R#7"* ]]'
check "9 two comment pages both read (page 2 has #2)" '[[ "$out" == *"O/R#2"* ]]'
check "11 by-claude card, no comment: not NO-REPLY" '[[ "$out" != *"O/R#8"* ]]'
check "12 user comment on a by-claude card: UNANSWERED" '[[ "$out" == *"UNANSWERED  O/R#9"* ]]'
check "13 non-owner issue: not NO-REPLY, title never shown" '[[ "$out" != *"NO-REPLY    O/R#10"* ]] && [[ "$out" != *"STRANGER"* ]]'
check "14 non-owner comment last: not UNANSWERED (Claude replied to the owner)" '[[ "$out" != *"UNANSWERED  O/R#1 "* ]]'
check "16 [router]/[L4 claude]/Manager: last: not UNANSWERED" '[[ "$out" != *"O/R#11 "* ]]'
check "17 [user1] relayed text: still UNANSWERED" '[[ "$out" == *"UNANSWERED  O/R#12"* ]]'
check "18 after close, already answered: not AFTER-CLOSE" '[[ "$out" != *"O/R#13"* ]]'
check "15 outsiders counted with issue numbers only" '[[ "$out" == *"OUTSIDER    O/R: 2 by non-owners (text not shown): #1, #10"* ]]'
check "20 stale card in Parked: not STALE (#593)" '[[ "$out" != *"STALE       O/R#14"* ]]'
check "21 stale card in Queued: still STALE (#593)" '[[ "$out" == *"STALE       O/R#15 queuedcard (no activity for 9 days)"* ]]'
check "24 vpn-login alert thread: not STALE (#736)" '[[ "$out" != *"O/R#16"* ]]'
check "25 other alert labels skipped (#736)" '[[ "$out" != *"O/R#17"* ]]'
out=$(GH=false python3 -I "$S" O/R 2>&1); rc=$?
check "10 gh fails: exit 1, said" '[ $rc -eq 1 ] && [[ "$out" == *"failed"* ]]'
# #421: [Ln service] tags are ours (the pattern is read from the tool)
out=$(python3 -I -c 'import sys,re; s=open(sys.argv[1]).read(); exec(re.search(r"^OWN_RE = .*$", s, re.M).group(0).replace("# ","#")); print(*[bool(OWN_RE.match(x)) for x in ("[L2 support] a","[L4 router] a","[L1 secretary] a","[user1] a","[Lx] a")])' "$S")
check "19 OWN_RE: [Ln service] ours, [user1] not (#421)" '[ "$out" = "True True True False False" ]'
out=$(BOARD_CARDS_CMD=false python3 -I "$S" O/R)
check "22 board unreadable: Parked card reported, no crash" '[[ "$out" == *"STALE       O/R#14"* ]]'
out=$(REPO=X/Y python3 -I "$S" O/R)
check "23 repo without the board: nothing Parked" '[[ "$out" == *"STALE       O/R#14"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
