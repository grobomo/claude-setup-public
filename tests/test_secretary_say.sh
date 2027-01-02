#!/bin/bash
# Tests for `secretary say`: a [claude] reply to an issue goes through
# the outbox (so the chat relay, #80/#96, sees it), not a direct gh
# comment. Fake gh (records POSTs), no network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# #2085: the daily ask cap is not under test here; many asks share one outbox.
export ASK_DAY_MAX=1000
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
path = ([x for x in a if x.startswith("repos/")] or [""])[0]
# #910: issues listed in GONE answer 404 (GET and POST); NET fails GETs
if any(path.startswith(g + "/") or path == g for g in os.environ.get("GONE", "").split()):
    sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
# #1018: REDIRECT="old/name=new/name ..." answers GET repos/old/name
# with the new full_name, like GitHub's rename redirect; other bare
# repo GETs answer their own name. GH_LOG records every call.
if os.environ.get("GH_LOG"):
    open(os.environ["GH_LOG"], "a").write(" ".join(a) + "\n")
if path.count("/") == 2 and "POST" not in a and not os.environ.get("NET"):
    m = dict(x.split("=", 1) for x in os.environ.get("REDIRECT", "").split())
    print(m.get(path[6:], path[6:])); sys.exit(0)
if os.environ.get("NET") and "POST" not in a:
    sys.stderr.write("read tcp: connection reset by peer\n"); sys.exit(1)
if "POST" in a:
    path = [x for x in a if x.startswith("repos/")][0]
    body = [x for x in a if x.startswith("body=")][0][5:]
    with open(os.environ["POSTS"], "a") as f:
        f.write(path + " " + body.replace("\n", "|") + "\n")
    print("{}"); sys.exit(0)
c = os.environ.get("COMMENTS")
if c and os.path.exists(c) and any("/comments" in x for x in a):
    print(open(c).read()); sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh POSTS=$T/posts REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
touch "$POSTS"
S="python3 -I $ROOT/tools/secretary"
rows() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); print(c.execute("SELECT count(*) FROM outbox WHERE issue=? AND repo=?",(int(sys.argv[2]),sys.argv[3])).fetchone()[0])' "$SECRETARY_DB" "$1" "$2"; }

out=$($S say '#9' "step 2 failed" 2>&1)
check "say queues one outbox row for o/r#9" '[ $? -eq 0 ] && [ "$(rows 9 o/r)" = 1 ]'
check "say does not post by itself (relay does)" '[ ! -s "$POSTS" ]'
$S relay >/dev/null 2>&1
out=$(cat "$POSTS")
check "relay posts it with the [L4 claude] tag (#428)" 'echo "$out" | grep -q "repos/o/r/issues/9/comments \[L4 claude\] step 2 failed"'
out=$($S say '#9' "[claude] already marked" 2>&1); $S relay >/dev/null 2>&1
out=$(cat "$POSTS")
check "mark is not doubled" '! grep -q "\[claude\] \[claude\]\|\[L4 claude\] \[" "$POSTS"'
check "old [claude] text is kept as is (#428)" 'grep -q "comments \[claude\] already marked" "$POSTS"'
out=$($S say 'x/y#4' "other repo" 2>&1)
check "OWNER/NAME#N goes to that repo" '[ "$(rows 4 x/y)" = 1 ]'
f=$T/reply.md; printf 'line one\nline two\n' > "$f"
out=$($S say '#9' -F "$f" 2>&1); $S relay >/dev/null 2>&1
check "-F FILE: body read from file, lines kept" 'grep -q "line one|line two" "$POSTS"'
out=$($S say 9 "x" 2>&1)
check "issue must be #N or OWNER/NAME#N" '[ $? -eq 2 ]'
out=$($S say '#9' 2>&1)
check "text is required" '[ $? -eq 2 ]'
out=$($S say '#9' -F "$T/missing" 2>&1)
check "missing -F file is refused" '[ $? -ne 0 ] && [ "$(rows 9 o/r)" = 3 ]'
printf 'is it fine?\n' > "$T/q"; : > "$POSTS"
out=$($S say '#9' --no-ask -F "$T/q" 2>&1); rc=$?
check "F1 flags after #N accepted (#419)" '[ $rc -eq 0 ] && [ "$(rows 9 o/r)" = 4 ]'
out=$($S say --no-ask '#9' -F "$T/q" 2>&1)
check "F1b flags before #N still work" '[ $? -eq 0 ] && [ "$(rows 9 o/r)" = 5 ]'
out=$($S say '#9' --as L2 --no-ask -F "$T/q" 2>&1); $S relay >/dev/null 2>&1
check "F1c --as and --no-ask after #N, any order (#419)" 'grep -qF "[L2] is it fine?" "$POSTS"'
out=$($S say '#9' --no-ask "plain text?" 2>&1)
check "F1d --no-ask then inline text" '[ $? -eq 0 ] && [ "$(rows 9 o/r)" = 7 ]'
out=$($S say '#9' --as nobody "x" 2>&1)
check "F1e bad --as after #N refused" '[ $? -eq 2 ] && [ "$(rows 9 o/r)" = 7 ]'
out=$($S say '#9' --bogus "x" 2>&1)
check "F1f unknown flag refused, nothing queued" '[ $? -eq 2 ] && [ "$(rows 9 o/r)" = 7 ]'
out=$($S say '#9' "/tmp/body.md" 2>&1)
check "F1g body that is only a file path refused (#419)" '[ $? -eq 2 ] && [ "$(rows 9 o/r)" = 7 ]'
out=$($S say '#9' "see /tmp/body.md for it" 2>&1)
check "F1h path inside a sentence is fine" '[ $? -eq 0 ]'
out=$($S say '#9' -F "$T/body" extra 2>&1)
check "F2 -F with extra words refused (#406)" '[ $? -eq 2 ] && [ "$(rows 9 o/r)" = 8 ]'

# #159: bare repo paths become links to LINK_REPO (public repo)
export LINK_REPO=O/P; : > "$POSTS"
out=$($S say '#9' 'see wiki/lessons.md and `tools/board`.' 2>&1); $S relay >/dev/null 2>&1
check "L1 bare repo path -> GitHub link (#159)" 'grep -qF "[wiki/lessons.md](https://github.com/O/P/blob/main/wiki/lessons.md)" "$POSTS"'
check "L2 \`path\` keeps its backticks (#159)" 'grep -qF "[\`tools/board\`](https://github.com/O/P/blob/main/tools/board)." "$POSTS"'
: > "$POSTS"
printf '```text\nwiki/lessons.md\n```\nwiki/nope.md [x](wiki/lessons.md) tools/board:12 x/../../etc/passwd\n' > "$f"
out=$($S say '#9' -F "$f" 2>&1); $S relay >/dev/null 2>&1
check "L3 fence, missing file, link, .. untouched; :N -> #LN (#159)" 'grep -qF "\`\`\`text|wiki/lessons.md|\`\`\`|wiki/nope.md [x](wiki/lessons.md) [tools/board:12](https://github.com/O/P/blob/main/tools/board#L12) x/../../etc/passwd" "$POSTS"'
# #1229: an anchor stays in the link; linking twice changes nothing
out=$(printf 'wiki/lessons.md#top and [x](wiki/lessons.md)\n' | python3 -I "$ROOT/tools/link_paths.py")
check "L7 path#anchor linked whole (#1229)" '[ "$out" = "[wiki/lessons.md#top](https://github.com/O/P/blob/main/wiki/lessons.md#top) and [x](wiki/lessons.md)" ]'
check "L8 linkify twice = once (#1229)" '[ "$(printf "%s\n" "$out" | python3 -I "$ROOT/tools/link_paths.py")" = "$out" ]'
export LINK_REPO=''; : > "$POSTS"
out=$($S say '#9' 'see wiki/lessons.md' 2>&1); $S relay >/dev/null 2>&1
check "L4 LINK_REPO empty: no links (#159)" 'grep -qF "[L4 claude] see wiki/lessons.md" "$POSTS"'

# #48: `next` shows the open question a reply answers
item() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO items(gh_key,kind,issue,body,created,status,repo) VALUES(?,?,?,?,?,?,?)",(sys.argv[2],"comment",int(sys.argv[3]),sys.argv[4],sys.argv[5],"waiting","o/r")); c.commit()' "$SECRETARY_DB" "$@"; }
$S say '#21' 'Pick one. <!-- ask: a|b -->' >/dev/null 2>&1
item k1 21 a 2099-01-01T00:00:00Z
out=$($S next 2>&1)
check "Q1 reply shows the question and options" 'echo "$out" | grep -q "^ANSWERS YOUR QUESTION (asked .*options: a|b)" && echo "$out" | grep -qx "Pick one."'
$S "done" "$(echo "$out" | sed -n "s/^ITEM \([0-9]*\).*/\1/p")" >/dev/null 2>&1
$S say '#22' 'plain note' >/dev/null 2>&1
item k2 22 thanks 2099-01-01T00:00:00Z
out=$($S next 2>&1)
check "Q2 no question asked: no line" '! echo "$out" | grep -q ANSWERS && echo "$out" | grep -qx thanks'
$S "done" "$(echo "$out" | sed -n "s/^ITEM \([0-9]*\).*/\1/p")" >/dev/null 2>&1
$S say '#23' 'Q? <!-- ask: x|y -->' >/dev/null 2>&1
item k3 23 early 2000-01-01T00:00:00Z
out=$($S next 2>&1)
check "Q3 comment older than the question: no line" '! echo "$out" | grep -q ANSWERS'


# #274: a bare @login notifies that GitHub user; refuse it
n0=$(rows 30 o/r)
out=$($S say '#30' 'ping @claude2 please' 2>&1); rc=$?
check "M1 bare @login refused, nothing queued (#274)" "[ $rc -eq 2 ] && [ \"\$(rows 30 o/r)\" = $n0 ]"' && echo "$out" | grep -q "@claude2"'
$S say '#30' 'see `@claude2` and ```|@x|```' >/dev/null 2>&1
check "M2 @login in code is fine (#274)" '[ "$(rows 30 o/r)" = 1 ]'
$S say '#30' 'mail a@example.com, owner @o, team x/@y' >/dev/null 2>&1
check "M3 email and the repo owner pass (#274)" '[ "$(rows 30 o/r)" = 2 ]'
$S 'done' "$($S next 2>&1 | sed -n "s/^ITEM \([0-9]*\).*/\1/p")" >/dev/null 2>&1
item k4 31 hi 2099-01-01T00:00:00Z
id=$($S next 2>&1 | sed -n "s/^ITEM \([0-9]*\).*/\1/p")
$S 'done' "$id" 'thanks @someone' >/dev/null 2>&1; rc=$?
check "M4 done with a bare @login refused (#274)" "[ $rc -eq 2 ]"' && [ "$(rows 31 o/r)" = 0 ]'
SAY_MENTIONS=someone $S 'done' "$id" 'thanks @someone' >/dev/null 2>&1
check "M5 SAY_MENTIONS allows a login (#274)" '[ "$(rows 31 o/r)" = 1 ]'
out=$($S say '#32' 'an unclosed `@claude2 tick' 2>&1); rc=$?
check "M6 unclosed backtick does not hide @login (#274)" "[ $rc -eq 2 ]"' && [ "$(rows 32 o/r)" = 0 ]'
out=$($S remind '#33' 2099-01-01 'ping @claude2' 2>&1); rc=$?
check "M7 remind with a bare @login refused (#274)" "[ $rc -eq 2 ]"' && [ "$(rows 33 o/r)" = 0 ]'
$S remind '#33' 2099-01-01 'ping `@claude2`' >/dev/null 2>&1
check "M8 remind with @login in code is fine (#274)" '[ "$(rows 33 o/r)" = 1 ]'

# #276: say --as SPEAKER tags the comment with its real speaker
: > "$POSTS"
$S say --as L2 '#40' 'Suggested priority P2.' >/dev/null 2>&1
$S say --as router '#40' 'Queued for claude2' >/dev/null 2>&1
$S say --as router '#40' '[router] already tagged' >/dev/null 2>&1
$S say '#40' '[L2] Brief: no --as' >/dev/null 2>&1
$S relay >/dev/null 2>&1
check "S1 --as L2 -> [L2] comment (#276)" 'grep -qx "repos/o/r/issues/40/comments \[L2\] Suggested priority P2." "$POSTS"'
check "S2 --as router -> [router], not doubled (#276)" 'grep -qx "repos/o/r/issues/40/comments \[router\] Queued for claude2" "$POSTS" && grep -qx "repos/o/r/issues/40/comments \[router\] already tagged" "$POSTS"'
$S say --as 'L2 support' '#40' 'Suggested priority P3.' >/dev/null 2>&1
$S say --as 'L4 router' '#40' 'Merge sweep note' >/dev/null 2>&1
$S relay >/dev/null 2>&1
check "S13 --as 'L2 support' -> [L2 support] first (#421)" 'grep -qx "repos/o/r/issues/40/comments \[L2 support\] Suggested priority P3." "$POSTS"'
check "S14 --as 'L4 router' -> [L4 router] first (#421)" 'grep -qx "repos/o/r/issues/40/comments \[L4 router\] Merge sweep note" "$POSTS"'
# #434: a monitor passes its tag both as --as and in the text: one tag
$S say --as 'L4 vpn-login-alert' '#434' '[L4 vpn-login-alert] 1 VPN login.' >/dev/null 2>&1
$S relay >/dev/null 2>&1
check "S15 --as plus the same tag in the text: not doubled (#434)" 'grep -qx "repos/o/r/issues/434/comments \[L4 vpn-login-alert\] 1 VPN login." "$POSTS"'
check "S3 no --as: [L4 claude] first (#276)" 'grep -qx "repos/o/r/issues/40/comments \[L4 claude\] \[L2\] Brief: no --as" "$POSTS"'
n0=$(rows 40 o/r)
out=$($S say --as user1 '#40' 'pretend to be the user' 2>&1); rc=$?
check "S4 speaker not on the allow-list refused (#276)" "[ $rc -eq 2 ] && [ \"\$(rows 40 o/r)\" = $n0 ]"' && echo "$out" | grep -q "claude, router, Ln"'
out=$($S say --as router 2>&1); rc=$?
check "S5 --as without issue/text: usage error (#276)" "[ $rc -eq 2 ]"
out=$($S say --as router '#40' 'text' 2>&1)
check "S6 --as placeholder still refused (#276)" '[[ "$out" == *placeholder* ]]'
out=$($S say '#41' 'pick? <!-- ask: a||b -->' 2>&1); rc=$?
check "S7 ask marker with an empty option refused (#284)" '[ $rc -eq 2 ] && [ "$(rows 41 o/r)" = 0 ] && [[ "$out" == *"empty option"* ]]'
out=$($S say '#41' 'pick? <!-- ask: red | blue -->' 2>&1); rc=$?
check "S8 good ask marker queued (#284)" '[ $rc -eq 0 ] && [ "$(rows 41 o/r)" = 1 ]'
# #299: workers speak as "L3 claudeN", N 2..9
: > "$POSTS"
$S say --as 'L3 claude3' '#40' 'PR opened' >/dev/null 2>&1
$S say --as 'L3 claude9' '#40' '[L3 claude9] already tagged' >/dev/null 2>&1
$S relay >/dev/null 2>&1
check "S9 --as 'L3 claude3' -> [L3 claude3] comment (#299)" 'grep -qx "repos/o/r/issues/40/comments \[L3 claude3\] PR opened" "$POSTS"'
check "S10 [L3 claude9] already tagged: not doubled (#299)" 'grep -qx "repos/o/r/issues/40/comments \[L3 claude9\] already tagged" "$POSTS"'
out=$($S say --as 'L3 claude3' '#40' '[L3 claude3] reply' 2>&1)
check "S11 reader strips [L3 claude3]: placeholder seen (#299)" '[[ "$out" == *placeholder* ]]'
n0=$(rows 40 o/r)
bad=0
for w in 'L3' 'L5 x' 'l3 claude3' 'L3  claude3' 'L3 Claude3' 'L3 a;b' 'L0'; do
  $S say --as "$w" '#40' 'hi' >/dev/null 2>&1; [ $? -eq 2 ] || bad=1
done
check "S12 bad speaker shapes exit 2, nothing queued (#299)" "[ $bad = 0 ] && [ \"\$(rows 40 o/r)\" = $n0 ]"
# #272: a question must come with buttons (ask_shape)
out=$($S say '#50' 'Should I merge it?' 2>&1); rc=$?
check "A1 last line ends in ? and no marker: refused (#272)" '[ $rc -eq 2 ] && [ "$(rows 50 o/r)" = 0 ] && [[ "$out" == *"looks like a question"* ]]'
printf 'Tests pass.\nReady?\n\n  \n' > "$f"
out=$($S say '#50' -F "$f" 2>&1); rc=$?
check "A2 trailing blank lines skipped: still refused (#272)" '[ $rc -eq 2 ] && [ "$(rows 50 o/r)" = 0 ]'
printf 'Why did it fail?\nThe cache was stale.\n' > "$f"
$S say '#50' -F "$f" >/dev/null 2>&1
check "A3 ? on an earlier line only: queued (#272)" '[ "$(rows 50 o/r)" = 1 ]'
$S say --no-ask '#50' 'The user asked: why?' >/dev/null 2>&1
check "A4 --no-ask lets a quoted ? through (#272)" '[ "$(rows 50 o/r)" = 2 ]'
$S say --no-ask --as router '#50' 'who knows?' >/dev/null 2>&1
check "A5 --no-ask combines with --as (#272)" '[ "$(rows 50 o/r)" = 3 ]'
out=$($S say '#50' 'use' '--no-ask' 'then?' 2>&1); rc=$?
check "A6 --no-ask inside the text is not the flag (#272)" '[ $rc -eq 2 ] && [ "$(rows 50 o/r)" = 3 ]'
out=$($S say '#51' 'Merge? <!-- ask: yes -->' 2>&1); rc=$?
check "A7 marker with one button refused (#272)" '[ $rc -eq 2 ] && [ "$(rows 51 o/r)" = 0 ] && [[ "$out" == *"one button"* ]]'
$S say '#51' 'Which name? <!-- ask: reply in a comment -->' >/dev/null 2>&1
check "A8 one long free-text hint (route-act ask) queued (#272)" '[ "$(rows 51 o/r)" = 1 ]'
item k5 52 hello 2099-01-01T00:00:00Z
id=$($S next 2>&1 | sed -n "s/^ITEM \([0-9]*\).*/\1/p")
$S 'done' "$id" 'Shall I start?' >/dev/null 2>&1; rc=$?
check "A9 done with a bare question refused, item open (#272)" "[ $rc -eq 2 ]"' && [ "$(rows 52 o/r)" = 0 ] && $S next 2>&1 | grep -q "^ITEM $id"'
$S 'done' "$id" '/tmp/body.md' >/dev/null 2>&1; rc=$?
check "A9b done with only a file path refused, item open (#419)" "[ $rc -eq 2 ]"' && $S next 2>&1 | grep -q "^ITEM $id"'
o1=$($S 'done' "$id" --no-ask --react eyes 'x?' 2>&1)
o2=$($S 'done' "$id" --react eyes --no-ask 'x?' 2>&1)
out="$o1 / $o2"
check "A10a --no-ask before/after --react is parsed (#272)" '[[ "$o1" == *"no GitHub comment"* && "$o2" == *"no GitHub comment"* ]]'
$S 'done' "$id" --no-ask 'Rhetorical, right?' >/dev/null 2>&1
check "A10b done --no-ask posts it (#272)" '[ "$(rows 52 o/r)" = 1 ]'
# #419: `done ID -F FILE --no-ask` (flag after the file)
item k7 54 hi 2099-01-01T00:00:00Z
id=$($S next 2>&1 | sed -n "s/^ITEM \([0-9]*\).*/\1/p")
printf 'Is it fine, though?\n' > "$T/dq"
$S 'done' "$id" -F "$T/dq" >/dev/null 2>&1; rc=$?
check "A11a done -F with a question, no flag: refused, open (#419)" "[ $rc -eq 2 ]"' && [ "$(rows 54 o/r)" = 0 ] && $S next 2>&1 | grep -q "^ITEM $id"'
$S 'done' "$id" -F "$T/dq" --no-ask >/dev/null 2>&1; rc=$?
check "A11b done -F FILE --no-ask closes and queues the file text (#419)" "[ $rc -eq 0 ]"' && [ "$(rows 54 o/r)" = 1 ] && ! $S next 2>&1 | grep -q "^ITEM $id" && $S relay >/dev/null 2>&1 && grep -qF "[L4 claude] Is it fine, though?" "$POSTS"'
# ask -> note -> ask: the newest comment still has buttons (#272)
pickq() { python3 -I -c 'import sqlite3,sys; sys.path.insert(0,sys.argv[3]); import ask_rules as a; c=sqlite3.connect(sys.argv[1]); b=[r[0] for r in c.execute("SELECT body FROM outbox WHERE issue=? ORDER BY id DESC",(int(sys.argv[2]),))]; p=a.pick(b); print(p.state, "|".join(p.buttons))' "$SECRETARY_DB" "$1" "$ROOT/modules/comms-app"; }
$S say '#53' 'Deploy now? <!-- ask: deploy now|hold -->' >/dev/null 2>&1
out=$($S say '#53' 'Also: is the log clean?' 2>&1); rc=$?
check "Q4 ask -> note ending in ?: refused (#272)" '[ $rc -eq 2 ] && [ "$(rows 53 o/r)" = 1 ] && [ "$(pickq 53)" = "question deploy now|hold|Explain first" ]'
item k6 53 yes 2099-01-01T00:00:00Z
$S say '#53' 'Deployed.' >/dev/null 2>&1
$S say '#53' 'Roll back? <!-- ask: keep it|roll back -->' >/dev/null 2>&1
check "Q5 ask -> answer -> note -> ask: buttons shown (#272)" '[ "$(rows 53 o/r)" = 3 ] && [ "$(pickq 53)" = "question keep it|roll back|Explain first" ]'
# #389: the user's reply is on GitHub but not polled into items yet:
# say --no-ask must post, not "would hide open question"
export COMMENTS=$T/comments.json
$S say '#60' 'Later or now? <!-- ask: later|now -->' >/dev/null 2>&1
echo '[]' > "$COMMENTS"
out=$($S say --no-ask '#60' 'Note, no question.' 2>&1); rc=$?
check "Q6 ask, no reply anywhere: still refused (#389)" '[ $rc -eq 2 ] && [ "$(rows 60 o/r)" = 1 ]'
echo '[{"body":"[claude] bot","author_association":"OWNER","created_at":"2099-01-01T00:00:00Z"},{"body":"Later","author_association":"NONE","created_at":"2099-01-01T00:00:00Z"},{"body":"old","author_association":"OWNER","created_at":"2000-01-01T00:00:00Z"}]' > "$COMMENTS"
out=$($S say --no-ask '#60' 'Note, no question.' 2>&1); rc=$?
check "Q7 only claude/outsider/old comments: refused (#389)" '[ $rc -eq 2 ] && [ "$(rows 60 o/r)" = 1 ]'
echo '[{"body":"Later","author_association":"OWNER","created_at":"2099-01-01T00:00:00Z"}]' > "$COMMENTS"
out=$($S say --no-ask '#60' 'Note, no question.' 2>&1); rc=$?
check "Q8 owner replied on GitHub, not polled: posts (#389)" '[ $rc -eq 0 ] && [ "$(rows 60 o/r)" = 2 ]'
# #525: gh missing must not crash say: warn, treat as not answered
$S say "#625" "Ship it or wait? <!-- ask: ship|wait -->" >/dev/null 2>&1
out=$(GH=/nonexistent/gh $S say --no-ask '#625' 'Note, no question.' 2>&1); rc=$?
check "Q9 gh missing: refused cleanly, warning, no traceback (#525)" '[ $rc -eq 2 ] && [[ "$out" == *"warning: cannot run gh"* ]] && [[ "$out" != *Traceback* ]] && [ "$(rows 625 o/r)" = 1 ]'
# #427, #457: done on a p0 item (local, issue 0) posts the ack on
# the P0 card named in its title, not nowhere
unset COMMENTS
id=$($S add-local p0 "P0 #71: all hands" "picked" | grep -o '[0-9]*$')
out=$($S "done" "$id" "On it, all hands on #71." 2>&1); rc=$?
check "FA1 p0 done: reply queued for #71 (#427)" '[ $rc -eq 0 ] && [ "$(rows 71 o/r)" = 1 ] && [[ "$out" == *"reply queued"* ]]'
id=$($S add-local p0 "P0 x/y#72: all hands" "picked" | grep -o '[0-9]*$')
out=$($S "done" "$id" "On it." 2>&1)
check "FA2 p0 title OWNER/NAME#N: reply goes to that repo (#427)" '[ "$(rows 72 x/y)" = 1 ] && [ "$(rows 72 o/r)" = 0 ]'
id=$($S add-local p0 "P0 #73 ended" "ended" | grep -o '[0-9]*$')
out=$($S "done" "$id" 2>&1)
check "FA3 p0 done without text: nothing queued (#427)" '[ "$(rows 73 o/r)" = 0 ]'
id=$($S add-local chat "P0 #74: all hands" "not a p0" | grep -o '[0-9]*$')
out=$($S "done" "$id" "x" 2>&1)
check "FA4 other local kinds still post nowhere (#427)" '[ "$(rows 74 o/r)" = 0 ]'
id=$($S add-local p0 "P0 #75 ended" "ended" | grep -o '[0-9]*$')
out=$($S "done" "$id" "Noted, P0 over." 2>&1)
check "FA5 p0 ended item: ack on that card too (#457)" '[ "$(rows 75 o/r)" = 1 ]'

# #420: no re-asks, test-step lint
$S say '#61' 'Pick. <!-- ask: alpha|beta -->' >/dev/null 2>&1
out=$($S say '#62' 'Pick. <!-- ask: Alpha | beta -->' 2>&1); rc=$?
check "R1 same marker on a 2nd issue within 24h refused (#420)" '[ $rc -eq 2 ] && [ "$(rows 62 o/r)" = 0 ] && echo "$out" | grep -q "#61"'
out=$($S say '#62' 'Pick. <!-- ask: alpha|gamma -->' 2>&1); rc=$?
check "R2 different marker on another issue is fine" '[ $rc -eq 0 ] && [ "$(rows 62 o/r)" = 1 ]'
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("UPDATE outbox SET created=? WHERE issue=61",("2000-01-01T00:00:00Z",)); c.commit()' "$SECRETARY_DB"
out=$($S say '#63' 'Pick. <!-- ask: alpha|beta -->' 2>&1); rc=$?
check "R3 same marker, first ask older than 24h: allowed" '[ $rc -eq 0 ] && [ "$(rows 63 o/r)" = 1 ]'
item k61 61 alpha 2099-01-01T00:00:00Z
out=$($S say '#61' 'Again. <!-- ask: alpha|beta -->' 2>&1); rc=$?
check "R4 same marker asked and answered on this issue refused (#420)" '[ $rc -eq 2 ] && [ "$(rows 61 o/r)" = 1 ] && echo "$out" | grep -q "already asked and answered"'
out=$($S say '#61' 'New. <!-- ask: delta|epsilon -->' 2>&1); rc=$?
check "R5 a new marker after the answer is fine" '[ $rc -eq 0 ]'
$S say '#64' 'How to test: a. <!-- ask: ok|problem -->' >/dev/null 2>&1
out=$($S say '#65' 'How to test: b. <!-- ask: OK | problem -->' 2>&1); rc=$?
check "R6 test-step buttons on a 2nd card in 24h are fine" '[ $rc -eq 0 ] && [ "$(rows 65 o/r)" = 1 ]'
item k64 64 problem 2099-01-01T00:00:00Z
out=$($S say '#64' 'How to test, after the fix. <!-- ask: ok|problem -->' 2>&1); rc=$?
check "R7 test steps again after a problem answer are fine" '[ $rc -eq 0 ] && [ "$(rows 64 o/r)" = 2 ]'
# #619: the reused "Approval queue" issue: one ask per card set (hash)
$S say '#619' 'Approve: gsu 616. <!-- queue-ask:aaa111 --> <!-- ask: gsu done|hold -->' >/dev/null 2>&1
item k619 619 'gsu done' 2099-01-01T00:00:00Z
out=$($S say '#619' 'Approve: gsu 620. <!-- queue-ask:bbb222 --> <!-- ask: gsu done|hold -->' 2>&1); rc=$?
check "RQ1 answered batch, new queue-ask hash: allowed (#619)" '[ $rc -eq 0 ] && [ "$(rows 619 o/r)" = 2 ]'
item k619b 619 'gsu done' 2099-01-02T00:00:00Z
out=$($S say '#619' 'Approve: gsu 620. <!-- queue-ask:bbb222 --> <!-- ask: gsu done|hold -->' 2>&1); rc=$?
check "RQ2 answered batch, same hash: refused (#619)" '[ $rc -eq 2 ] && [ "$(rows 619 o/r)" = 2 ] && echo "$out" | grep -q "already asked and answered"'
$S say '#620' 'Hold or go? <!-- ask: gsu done|hold -->' >/dev/null 2>&1
item k620 620 hold 2099-01-01T00:00:00Z
out=$($S say '#620' 'Hold or go now? <!-- ask: gsu done|hold -->' 2>&1); rc=$?
check "RQ3 plain ask, no queue-ask marker: still refused (#619)" '[ $rc -eq 2 ] && [ "$(rows 620 o/r)" = 1 ]'
# #472: same buttons, different question text -> allowed
$S say '#80' 'Merge PR 274 for card #465 now? <!-- ask: merge|problem -->' >/dev/null 2>&1
out=$($S say '#81' 'Should the bot publish the wiki export to the public repo? <!-- ask: merge|problem -->' 2>&1); rc=$?
check "T1 same buttons, different text, 2nd issue: allowed (#472)" '[ $rc -eq 0 ] && [ "$(rows 81 o/r)" = 1 ]'
out=$($S say '#82' 'Merge PR 301 for card #467 now? <!-- ask: merge|problem -->' 2>&1); rc=$?
check "T2 same text, other numbers and links, <24h: refused (#472)" '[ $rc -eq 2 ] && [ "$(rows 82 o/r)" = 0 ] && echo "$out" | grep -q "#80"'
printf 'How to test #70:\n  rn board list\n  curl http://x\n' > "$T/t1.txt"
out=$($S say '#70' -F "$T/t1.txt" 2>&1); rc=$?
check "L1 test steps with rn or curl refused (#420, #440)" '[ $rc -eq 2 ] && [ "$(rows 70 o/r)" = 0 ] && echo "$out" | grep -q "rn board list; curl http://x"'
printf 'How to test #70:\n  gsu 440\n' > "$T/t2.txt"
out=$($S say '#70' -F "$T/t2.txt" 2>&1); rc=$?
check "L2 test steps with only gsu pass" '[ $rc -eq 0 ] && [ "$(rows 70 o/r)" = 1 ]'
printf 'Please run:\n```\ncd ~/claude-setup\ngit pull\n```\n' > "$T/t3.txt"
out=$($S say '#72' -F "$T/t3.txt" 2>&1); rc=$?
check "L4 say with a cd/git block refused (#440)" '[ $rc -eq 2 ] && [ "$(rows 72 o/r)" = 0 ] && echo "$out" | grep -q "run it yourself\|Run it yourself"'
printf 'Approve on the phone:\n```\ngsu 440\n```\n' > "$T/t4.txt"
out=$($S say '#72' -F "$T/t4.txt" 2>&1); rc=$?
check "L5 say with a gsu block allowed (#440)" '[ $rc -eq 0 ] && [ "$(rows 72 o/r)" = 1 ]'
printf 'Can you check this?\n```sh\nls -l /tmp\n```\n<!-- ask: done|skip -->\n' > "$T/t5.txt"
out=$($S say '#73' -F "$T/t5.txt" 2>&1); rc=$?
check "L6 non-How-to-test ask with code refused (#440)" '[ $rc -eq 2 ] && [ "$(rows 73 o/r)" = 0 ]'
printf 'Flow:\n```text\ncd -> git\n```\n' > "$T/t6.txt"
out=$($S say '#73' -F "$T/t6.txt" 2>&1); rc=$?
check "L7 a text fence (diagram) is allowed (#440)" '[ $rc -eq 0 ] && [ "$(rows 73 o/r)" = 1 ]'
out=$($S remind '#74' 2099-01-01 $'Run:\n```\ngit pull\n```' 2>&1); rc=$?
check "L8 remind is checked too (#440)" '[ $rc -eq 2 ] && [ "$(rows 74 o/r)" = 0 ] && echo "$out" | grep -q "git pull"'
out=$($S say '#71' 'Shipped. Example:
  curl http://x' 2>&1); rc=$?
check "L3 indented lines outside How to test are not linted" '[ $rc -eq 0 ]'

# #439: test steps (ok|problem) move the card to Verify, not Waiting on user
printf '#!/bin/bash\necho "$*" >> "%s"\n' "$T/board.log" > "$T/board"; chmod +x "$T/board"
: > "$T/board.log"
BOARD_CMD=$T/board $S say '#80' 'How to test #80: rn board list <!-- ask: ok|problem -->' >/dev/null 2>&1
check "V1 say with ok|problem -> board verify 80 (#439)" 'grep -q "^verify 80 --no-test " "$T/board.log" && ! grep -q "^move" "$T/board.log"'
: > "$T/board.log"
BOARD_CMD=$T/board $S say '#81' 'Which one? <!-- ask: cyan|mauve -->' >/dev/null 2>&1
check "V2 other question still -> Waiting on user" 'grep -qx "move 81 Waiting on user" "$T/board.log" && ! grep -q "^verify" "$T/board.log"'
: > "$T/board.log"
BOARD_CMD=$T/board $S say '#82' 'Plain note.' >/dev/null 2>&1
check "V3 no marker -> board untouched" '[ ! -s "$T/board.log" ]'

# #2874: a say repeating the open ask's marker is not a new ask: no board call
BOARD_CMD=$T/board $S say "#183" "Pick a theme? <!-- ask: teal|plum -->" >/dev/null 2>&1
: > "$T/board.log"
out=$(BOARD_CMD=$T/board $S say '#183' 'Status note while open. <!-- ask: teal | Plum -->' 2>&1); rc=$?
check "RP1 say repeating the open marker -> posted, no board call (#2874)" '[ $rc -eq 0 ] && [ ! -s "$T/board.log" ] && [ "$(rows 183 o/r)" = 2 ]'
out=$(BOARD_CMD=$T/board $S say '#183' 'Changed my mind. <!-- ask: red|blue -->' 2>&1); rc=$?
check "RP2 say with a NEW marker -> board move as today (#2874)" '[ $rc -eq 0 ] && grep -qx "move 183 Waiting on user" "$T/board.log"'

# #2075: done takes the same path as say
iid() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT id FROM items WHERE gh_key=?",(sys.argv[2],)).fetchone()[0])' "$SECRETARY_DB" "$1"; }
: > "$T/board.log"
item k790 790 hi 2099-01-01T00:00:00Z
BOARD_CMD=$T/board $S 'done' "$(iid k790)" 'How to test #790: rn board list <!-- ask: ok|problem -->' >/dev/null 2>&1
check "V4 done with ok|problem -> board verify (#2075)" 'grep -q "^verify 790 --no-test " "$T/board.log" && ! grep -q "^move" "$T/board.log"'
: > "$T/board.log"
item k791 791 hi 2099-01-01T00:00:00Z
BOARD_CMD=$T/board $S 'done' "$(iid k791)" 'Pick a shade. <!-- ask: teal|plum -->' >/dev/null 2>&1
check "V5 done with a choice -> Waiting on user (#2075)" 'grep -qx "move 791 Waiting on user" "$T/board.log" && ! grep -q "^verify" "$T/board.log"'
# #2673: a bullet that quotes a marker is not an ask: no board move
: > "$T/board.log"
BOARD_CMD=$T/board $S say --no-ask '#83' $'Note:\n- the test marker is "<!-- ask: ok|problem -->" here' >/dev/null 2>&1
check "V6 quoted marker in a bullet -> no Verify, no move (#2673)" '[ ! -s "$T/board.log" ] && [ "$(rows 83 o/r)" = 1 ]'
: > "$T/board.log"
BOARD_CMD=$T/board $S say '#84' $'How to test #84: open it\n<!-- ask: ok|problem -->' >/dev/null 2>&1
check "V7 marker on its own last line -> board verify (#2673)" 'grep -q "^verify 84 --no-test " "$T/board.log"'

# #431: with no --as, the default tag follows the account: a worker
# (claude2..9) is [L3 claudeN], never the manager's [L4 claude].
# Login faked via env (getpass reads LOGNAME/USER); own DB.
unset COMMENTS; : > "$POSTS"
as_user() { u=$1; shift; env -u CLAUDE_AGENT LOGNAME="$u" USER="$u" SECRETARY_DB="$T/w.db" python3 -I "$ROOT/tools/secretary" "$@"; }
as_user claude4 say '#70' 'Fix pushed.' >/dev/null 2>&1
as_user claude4 remind '#70' 2099-01-01 'recheck CI' >/dev/null 2>&1
wid=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT id FROM items WHERE kind=?",("reminder",)).fetchone()[0])' "$T/w.db")
as_user claude4 "done" "$wid" 'CI green now.' >/dev/null 2>&1
CLAUDE_AGENT=claude5 SECRETARY_DB=$T/w.db $S say '#70' 'Agent name wins.' >/dev/null 2>&1
as_user claude say '#70' 'Manager here.' >/dev/null 2>&1
SECRETARY_DB=$T/w.db $S relay >/dev/null 2>&1
out=$(cat "$POSTS")
check "W1 worker say, no --as -> [L3 claude4] (#431)" 'grep -qx "repos/o/r/issues/70/comments \[L3 claude4\] Fix pushed." "$POSTS"'
check "W2 worker remind note -> [L1 secretary], not [L4 claude] (#421, #431)" 'grep -q "^repos/o/r/issues/70/comments \[L1 secretary\] Reminder set for" "$POSTS"'
check "W3 worker done reply -> [L3 claude4] (#431)" 'grep -qx "repos/o/r/issues/70/comments \[L3 claude4\] CI green now." "$POSTS"'
check "W4 CLAUDE_AGENT=claude5 -> [L3 claude5] (#431)" 'grep -qx "repos/o/r/issues/70/comments \[L3 claude5\] Agent name wins." "$POSTS"'
check "W5 manager login -> [L4 claude] (#431)" 'grep -qx "repos/o/r/issues/70/comments \[L4 claude\] Manager here." "$POSTS"'
check "W6 no worker post claims [L4 claude] (#431)" '[ "$(grep -c "\[L4 claude\]" "$POSTS")" = 1 ]'

# #452: the manager decides an open ask (#450): say --decided posts
# "Decision (manager's call): ...", the app hides the buttons, and
# the closing is logged. CLAUDE_AGENT=claude = the manager.
: > "$POSTS"
$S say '#90' 'Keep the cache? <!-- ask: keep cache|drop cache -->' >/dev/null 2>&1
out=$($S say '#90' 'Plain note.' 2>&1); rc=$?
check "D1 plain say over the open ask: still refused (#177)" '[ $rc -eq 2 ] && [ "$(rows 90 o/r)" = 1 ] && [ "$(pickq 90)" = "question keep cache|drop cache|Explain first" ]'
out=$($S say --decided '#90' 'keep it, it saves a fetch.' 2>&1); rc=$?
check "D2 --decided closes the ask: queued, app pending_ask gone" '[ $rc -eq 0 ] && [ "$(rows 90 o/r)" = 2 ] && [ "$(pickq 90)" = "none " ]'
check "D3 the closing is logged (question options named)" '[[ "$out" == *"decided: closed the open question on o/r#90 (keep cache / drop cache)"* ]]'
$S relay >/dev/null 2>&1
check "D4 posted as the manager with the decision prefix" 'grep -qF "repos/o/r/issues/90/comments [L4 claude] Decision (manager'"'"'s call): keep it, it saves a fetch.||(Closes the open question: keep cache / drop cache.)" "$POSTS"'
out=$($S say --decided '#90' 'again' 2>&1); rc=$?
check "D5 no open ask left: --decided refused" '[ $rc -eq 2 ] && [ "$(rows 90 o/r)" = 2 ] && [[ "$out" == *"no open question on o/r#90"* ]]'
$S say '#91' 'Tabs or spaces? <!-- ask: tabs here|spaces here -->' >/dev/null 2>&1
item k91 91 tabs 2099-01-01T00:00:00Z
out=$($S say --decided '#91' 'spaces' 2>&1); rc=$?
check "D6 the user already answered: --decided refused" '[ $rc -eq 2 ] && [ "$(rows 91 o/r)" = 1 ]'
$S say '#92' 'Ship today? <!-- ask: ship today|ship monday -->' >/dev/null 2>&1
out=$($S say --decided '#92' 'Next: <!-- ask: x1|x2 -->' 2>&1); rc=$?
check "D7 --decided with a new ask marker: refused" '[ $rc -eq 2 ] && [ "$(rows 92 o/r)" = 1 ]'
out=$(CLAUDE_AGENT=claude3 $S say --decided '#92' 'ship today' 2>&1); rc=$?
check "D8 a worker cannot use --decided" '[ $rc -eq 2 ] && [ "$(rows 92 o/r)" = 1 ] && [[ "$out" == *"manager"* ]]'
# #850: open-ask prints the marker of the open ask in the outbox
out=$($S open-ask o/r#92 2>&1); rc=$?
check "O1 open-ask prints the open marker from the outbox" '[ $rc -eq 0 ] && [ "$out" = "<!-- ask: ship today|ship monday -->" ]'
out=$($S open-ask o/r#9 2>&1); rc=$?
check "O2 no ask on the issue: prints nothing, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$($S open-ask nonsense 2>&1); rc=$?
check "O3 bad target refused" '[ $rc -eq 2 ]'
# #910: say refuses an issue that does not exist; relay stops retrying 404
export GONE="repos/o/r/issues/831 repos/x/y/issues/831"
out=$($S say 'x/y#831' "note" 2>&1); rc=$?
check "N1 404: refused, nothing queued (#910)" '[ $rc -eq 2 ] && [ "$(rows 831 x/y)" = 0 ] && [[ "$out" == *"x/y#831 does not exist"* ]]'
check "N2 404 names the board repo (REPO), not hard-coded" '[[ "$out" == *"Board cards live in o/r: did you mean o/r#831?"* ]]'
out=$($S say '#831' "note" 2>&1); rc=$?
check "N3 404 on the board repo itself: no self-hint" '[ $rc -eq 2 ] && [ "$(rows 831 o/r)" = 0 ] && [[ "$out" != *"Board cards"* ]]'
out=$($S say 'x/y#832' "note" 2>&1); rc=$?
check "N4 200: queued, no warning" '[ $rc -eq 0 ] && [ "$(rows 832 x/y)" = 1 ] && [[ "$out" != *warning* ]]'
out=$(NET=1 $S say 'x/y#833' "note" 2>&1); rc=$?
check "N5 network error: queued with a warning" '[ $rc -eq 0 ] && [ "$(rows 833 x/y)" = 1 ] && [[ "$out" == *"warning: could not check that x/y#833"* ]]'
# a row that got queued before the issue vanished (old say, or deleted)
$S relay >/dev/null 2>&1; : > "$POSTS"
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO outbox(issue, body, created, repo) VALUES(831, ?, ?, ?)", ("lost", "2000-01-01T00:00:00Z", "o/r")); c.commit()' "$SECRETARY_DB"
$S say 'x/y#834' "fine" >/dev/null 2>&1
out=$($S relay 2>&1); rc=$?
check "N6 404 try 1: failed, retried later" '[ $rc -eq 1 ] && [[ "$out" == *"failed 1"* ]] && [[ "$out" != *dead* ]]'
check "N7 the other rows are sent" 'grep -q "issues/834/comments" "$POSTS"'
$S relay >/dev/null 2>&1; out=$($S relay 2>&1); rc=$?
check "N8 404 try 3: one dead line, exit 0 (#910)" '[ $rc -eq 0 ] && [ "$(grep -c "relay: dead: outbox row [0-9]* o/r#831: HTTP 404 after 3 tries" <<<"$out")" = 1 ]'
out=$($S relay 2>&1); rc=$?
check "N9 dead row: not retried, no line again" '[ $rc -eq 0 ] && [ "$out" = "relay: sent 0, failed 0" ]'
out=$($S status 2>&1)
check "N10 status: dead row is not outbox/failing" '[[ "$out" == *"outbox 0, failing no"* ]]'
unset GONE
# #1018: a renamed slug that redirects to another repo is refused
export REDIRECT="old/pub=o/board x/y=X/Y" GH_LOG=$T/ghlog; : > "$GH_LOG"
out=$($S say 'old/pub#674' "send back" 2>&1); rc=$?
check "R1 redirecting slug refused, nothing queued (#1018)" '[ $rc -eq 2 ] && [ "$(rows 674 old/pub)" = 0 ] && [ "$(rows 674 o/board)" = 0 ]'
check "R2 message names both and the fix" '[[ "$out" == *"refused: old/pub redirects to o/board; use o/board"* ]]'
check "R3 refused before the issue lookup" '! grep -q "repos/old/pub/issues" "$GH_LOG"'
out=$($S say 'x/y#840' "case only" 2>&1); rc=$?
check "R4 case-only difference is the same repo: queued" '[ $rc -eq 0 ] && [ "$(rows 840 x/y)" = 1 ]'
: > "$GH_LOG"
out=$($S say 'x/y#841' "a" 2>&1; $S say 'x/y#842' "b" 2>&1); rc=$?
check "R5 canonical slug passes" '[ $rc -eq 0 ] && [ "$(rows 842 x/y)" = 1 ]'
out=$($S remind 'old/pub#5' 2099-01-01 "later" 2>&1); rc=$?
check "R6 remind refuses it too" '[ $rc -eq 2 ] && [ "$(rows 5 old/pub)" = 0 ]'
out=$($S watch-run o/r 77 'old/pub#5' 2>&1); rc=$?
check "R7 watch-run refuses it too" '[ $rc -eq 2 ] && [[ "$out" == *"redirects to o/board"* ]]'
unset REDIRECT GH_LOG

# #2204: a send-back on a PR revokes its merge approval (.ok)
cat > "$T/gh2" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
path = ([x for x in a if x.startswith("repos/")] or [""])[0]
if "POST" in a:
    print("{}"); sys.exit(0)
if a[:2] == ["pr", "view"]:
    st = os.environ.get("PRSTATE", "OPEN")
    if st == "FAIL":
        sys.stderr.write("boom\n"); sys.exit(1)
    print('{"state":"%s","mergedAt":"%s"}' % (st, "2026-12-22T10:00:00Z" if st == "MERGED" else "")); sys.exit(0)
if "--jq" in a and a[a.index("--jq") + 1] == ".pull_request != null":
    print("true" if path in os.environ.get("PRS", "").split() else "false"); sys.exit(0)
if path.count("/") == 2:
    print(path[6:]); sys.exit(0)
print("[]")
G
chmod +x "$T/gh2"
GH=$T/gh2 REVIEW_DIR="$T/rd"; export GH REVIEW_DIR
export PRS="repos/o/r/issues/7"
mkdir -p "$REVIEW_DIR"
mk() { rm -f "$REVIEW_DIR"/*; touch "$REVIEW_DIR/pr-7-abc.ok" "$REVIEW_DIR/pr-7-def.ok" "$REVIEW_DIR/pr-70-abc.ok" "$REVIEW_DIR/pr-8-abc.ok"; }
M='<!-- manager: changes -->'

mk; out=$($S say '#7' "$(printf 'fix the test\n%s' "$M")" 2>&1)
check "send-back on a PR removes every pr-7-*.ok" '[ ! -e "$REVIEW_DIR/pr-7-abc.ok" ] && [ ! -e "$REVIEW_DIR/pr-7-def.ok" ]'
check "prints revoked: for each" 'grep -q "^revoked: pr-7-abc.ok" <<<"$out" && grep -q "^revoked: pr-7-def.ok" <<<"$out"'
check "other PRs (8, 70) keep their .ok" '[ -e "$REVIEW_DIR/pr-8-abc.ok" ] && [ -e "$REVIEW_DIR/pr-70-abc.ok" ]'
mk; out=$($S say '#7' "just a note" 2>&1)
check "say without the marker keeps the .ok" '[ -e "$REVIEW_DIR/pr-7-abc.ok" ] && ! grep -q revoked <<<"$out"'
mk; out=$($S say '#7' "$(printf '%s\nmore text' "$M")" 2>&1)
check "marker not on the last line keeps the .ok" '[ -e "$REVIEW_DIR/pr-7-abc.ok" ]'
mk; out=$($S say '#9' "$(printf 'fix\n%s' "$M")" 2>&1)
check "send-back on an issue keeps the .ok" '[ -e "$REVIEW_DIR/pr-7-abc.ok" ] && [ -e "$REVIEW_DIR/pr-8-abc.ok" ]'
mk; out=$($S say '#9' "$(printf 'fix\n%s' "$M")" 2>&1)
mk; PRS="" out=$($S say '#8' "$(printf 'fix\n%s' "$M")" 2>&1)
check "issue #8 (not a PR) keeps pr-8-abc.ok" '[ -e "$REVIEW_DIR/pr-8-abc.ok" ]'

# #2542: refuse a send-back on a merged/closed PR
PRS="repos/o/r/issues/7"
for st in MERGED CLOSED FAIL; do
  # shellcheck disable=SC2034  # b is read inside check
  mk; b=$(rows 7 o/r); out=$(PRSTATE=$st $S say '#7' "$(printf 'fix\n%s' "$M")" 2>&1); rc=$?
  check "$st PR: refused, .ok kept, nothing queued" '[ $rc -eq 2 ] && [ -e "$REVIEW_DIR/pr-7-abc.ok" ] && [ "$(rows 7 o/r)" = "$b" ]'
done
check "MERGED message names the time" 'PRSTATE=MERGED $S say "#7" "$(printf "fix\n%s" "$M")" 2>&1 | grep -q "merged at 2026-12-22T10:00:00Z: file a follow-up card"'
mk
# shellcheck disable=SC2034
b=$(rows 7 o/r); out=$(PRSTATE=OPEN $S say '#7' "$(printf 'fix\n%s' "$M")" 2>&1)
check "OPEN PR: queued and .ok removed" '[ ! -e "$REVIEW_DIR/pr-7-abc.ok" ] && [ "$(rows 7 o/r)" = "$((b+1))" ]'

# #2138: a deny-list word in a reply to a non-board repo is refused
export b; b=$(rows 5 o/r)
out=$(PII_DENYLIST=secretword-xyz $S say 'x/y#5' "see SecretWord-XYZ/board" 2>&1); rc=$?
check "P1 deny-list word to a public repo refused (#2138)" '[ $rc -ne 0 ] && [ "$(rows 5 x/y)" = 0 ]'
check "P2 error shows only the masked word" 'echo "$out" | grep -q "sec\.\.\." && ! echo "$out" | grep -qi secretword-xyz'
out=$(PII_DENYLIST=secretword-xyz $S say '#5' "see secretword-xyz/board" 2>&1); rc=$?
check "P3 same text to the board repo posts" '[ $rc -eq 0 ] && [ "$(rows 5 o/r)" = "$((b+1))" ]'
out=$(PII_DENYLIST=secretword-xyz $S say 'x/y#5' "a secretword-xyzzy word" 2>&1)
check "P4 whole words only" '[ "$(rows 5 x/y)" = 1 ]'
# #2138 review: the done path (close()) checks too
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO items(gh_key,kind,issue,body,created,status,repo) VALUES(?,?,?,?,?,?,?)",("kp6","comment",6,"hi","2099-01-01T00:00:00Z","waiting","x/y")); c.commit()' "$SECRETARY_DB"
id=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT id FROM items WHERE gh_key=?",("kp6",)).fetchone()[0])' "$SECRETARY_DB")
out=$(PII_DENYLIST=secretword-xyz $S 'done' "$id" "see secretword-xyz now" 2>&1); rc=$?
check "P6 done to a public repo with a deny-list word: refused, open" '[ $rc -eq 2 ] && [ "$(rows 6 x/y)" = 0 ] && [[ "$out" == *"deny-list word"* ]]'
out=$(PII_DENYLIST=secretword-xyz $S 'done' "$id" "all clean now" 2>&1); rc=$?
check "P7 done with clean text: queued" '[ $rc -eq 0 ] && [ "$(rows 6 x/y)" = 1 ]'
# empty PII_DENYLIST means no list (denylist() returns []), never the host file
out=$(PII_DENYLIST='' $S say 'x/y#5' "no list here" 2>&1); rc=$?
check "P5 no deny-list: warn and post" '[ $rc -eq 0 ] && echo "$out" | grep -q "no deny-list" && [ "$(rows 5 x/y)" = 2 ]'

# Card #3321 (part of #1728): relay holds a send-back whose named head
# is not the PR head any more
cat > "$T/gh3" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
path = ([x for x in a if x.startswith("repos/")] or [""])[0]
open(os.environ["GH_LOG"], "a").write(" ".join(a) + "\n")
if "POST" in a:
    body = [x for x in a if x.startswith("body=")][0][5:]
    open(os.environ["POSTS"], "a").write(path + " " + body.replace("\n", "|") + "\n")
    print("{}"); sys.exit(0)
if a[:2] == ["pr", "view"]:
    print('{"state":"OPEN","mergedAt":""}'); sys.exit(0)
if "--jq" in a and a[a.index("--jq") + 1] == ".pull_request != null":
    print("true"); sys.exit(0)
if "/pulls/" in path:
    h = os.environ.get("HEAD", "")
    if h == "FAIL":
        sys.stderr.write("boom\n"); sys.exit(1)
    print(h); sys.exit(0)
if path.count("/") == 2:
    print(path[6:]); sys.exit(0)
print("[]")
G
chmod +x "$T/gh3"
export GH=$T/gh3 GH_LOG=$T/gh3.log SECRETARY_DB=$T/h.db
live() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT count(*) FROM outbox WHERE issue=? AND sent_at IS NULL AND COALESCE(last_error,\"\") NOT LIKE \"dead: %\"",(int(sys.argv[2]),)).fetchone()[0])' "$SECRETARY_DB" "$1"; }
X=0123456789abcdef0123456789abcdef0
sb() { $S say "#$1" "$(printf '%s\nfix it\n%s' "$2" "$M")" >/dev/null 2>&1; }
: > "$POSTS"; : > "$GH_LOG"
sb 61 'Manager: changes on abc1234.'
out=$(HEAD=abc1234$X $S relay 2>&1)
check "H1 head = named sha: posted once (#3321)" '[ "$(grep -c "issues/61/comments" "$POSTS")" = 1 ] && [ "$(live 61)" = 0 ]'
sb 62 'Manager: changes on abc1234.'
out=$(HEAD=def5678$X $S relay 2>&1)
check "H2 head moved: no POST, row not live, held line (#3321)" '! grep -q "issues/62/comments" "$POSTS" && [ "$(live 62)" = 0 ] && grep -q "^relay: held outbox row [0-9]*, PR 62 head moved" <<<"$out"'
# shellcheck disable=SC2034  # al is read inside check
al=$(python3 -I -c 'import sqlite3,sys; [print(r[0], "|", r[1]) for r in sqlite3.connect(sys.argv[1]).execute("SELECT title, body FROM items WHERE kind=?",("alert",))]' "$SECRETARY_DB")
check "H3 one alert names PR 62, abc1234, def5678 (#3321)" '[ "$(grep -c . <<<"$al")" = 1 ] && grep -q "PR 62" <<<"$al" && grep -q abc1234 <<<"$al" && grep -q def5678 <<<"$al"'
out=$(HEAD=def5678$X $S relay 2>&1)
check "H4 held row not retried (#3321)" '! grep -q "issues/62/comments" "$POSTS"'
sb 63 'Manager: changes on abc1234.'
out=$(HEAD=FAIL $S relay 2>&1)
check "H5 head unreadable: no POST, row live (#3321)" '! grep -q "issues/63/comments" "$POSTS" && [ "$(live 63)" = 1 ]'
out=$(HEAD=abc1234$X $S relay 2>&1)
check "H6 next relay posts it once (#3321)" '[ "$(grep -c "issues/63/comments" "$POSTS")" = 1 ] && [ "$(live 63)" = 0 ]'
: > "$GH_LOG"
sb 64 'Manager: changes requested.'
$S say '#65' 'a plain note' >/dev/null 2>&1
out=$(HEAD=FAIL $S relay 2>&1)
check "H7 no sha / plain comment: posted, no pulls call (#3321)" 'grep -q "issues/64/comments" "$POSTS" && grep -q "issues/65/comments" "$POSTS" && ! grep -q "/pulls/" "$GH_LOG"'
unset GH_LOG

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
