#!/bin/bash
# Tests for check-security-drift.py (#258, 1b #1030): temp manifest, temp
# files, fake poster. No network, no real settings read.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/w"
printf '%s\n' 'x = 1' '"--tools", "Read",' 'y = 2' > "$T/w/app.py"
echo '{"permissions":{"allow":["Read"]},"model":"opus"}' > "$T/w/settings.json"
printf 'tcp LISTEN 0 4096 0.0.0.0:22 x\ntcp LISTEN 0 5 127.0.0.1:45525 x\n' > "$T/w/ss.txt"
cat > "$T/say" <<'S'
#!/bin/sh
printf '%s|%s\n' "$2" "$3" >> "$SAID"
S
chmod +x "$T/say"
cat > "$T/m.json" <<M
{"entries": [
 {"name": "args", "path": "$T/w/app.py", "filter": "grep:--tools", "show": true},
 {"name": "settings", "path": "$T/w/settings.json", "filter": "settings"},
 {"name": "ports", "cmd": ["cat", "$T/w/ss.txt"], "filter": "ports", "show": true},
 {"name": "rc1ok", "cmd": ["sh", "-c", "exit 1"], "ok_rc": [0, 1]},
 {"name": "root", "needs_root": true, "path": "/nonexistent"}
]}
M
export GUARD_MANIFEST=$T/m.json GUARD_STATE=$T/st GUARD_SAY=$T/say SAID=$T/said
export GUARD_ANCHOR_FILE=$T/no-anchor-file  # #1053: never read the real one
P="python3 -I $D/check-security-drift.py"

out=$($P check 2>&1); rc=$?
check "1 no baseline: finding, exit 1" '[ $rc -eq 1 ] && grep -q "^no-baseline" <<<"$out"'
out=$($P baseline --approved https://example.invalid/1 2>&1)
A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
check "2 baseline prints a 64-hex anchor" '[[ $A =~ ^[0-9a-f]{64}$ ]]'
check "3 state files are mode 600" '[ "$(stat -c %a "$T/st/baseline.json" "$T/st/findings.jsonl" | sort -u)" = 600 ]'
out=$($P check --anchor "$A" 2>&1); rc=$?
check "4 clean run: exit 0, needs_root skipped" '[ $rc -eq 0 ] && grep -q "security-guard: clean" <<<"$out"'
out=$($P check 2>&1); rc=$?
check "5 missing anchor is a finding" '[ $rc -eq 1 ] && grep -q "^no-anchor" <<<"$out"'
echo 'model = "sonnet" changed' >> "$T/w/app.py"
sed -i 's/"opus"/"sonnet"/' "$T/w/settings.json"
printf 'tcp LISTEN 0 5 127.0.0.1:51234 x\n' >> "$T/w/ss.txt"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "6 unrelated lines, model key, ephemeral port: clean" '[ $rc -eq 0 ]'
sed -i 's/"Read",/"Read,Bash",/' "$T/w/app.py"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "7 widened --tools: drift with new value" '[ $rc -eq 1 ] && grep -q "^drift args: .*now: \"--tools\", \"Read,Bash\"" <<<"$out"'
sed -i 's/"Read,Bash",/"Read",/' "$T/w/app.py"
echo '{"permissions":{"allow":["Read"]},"hooks":{"Stop":[{"x":1}]}}' > "$T/w/settings.json"
out=$($P check --anchor "$A" 2>&1)
check "8 planted hook: settings drift" 'grep -q "^drift settings" <<<"$out"'
echo '{"permissions":{"allow":["Read"]},"model":"opus"}' > "$T/w/settings.json"
TOK="ghp_$(printf "%036d" 7)"  # fake, test-only
echo "$TOK 0.0.0.0:4444" > "$T/w/ss.txt"
sed -i 's/"filter": "ports", "show": true/"filter": "raw", "show": true/' "$T/m.json"
out=$($P check --anchor "$A" 2>&1)
check "9 planted token never in log or output" '! grep -rq "$TOK" "$T/st" && ! grep -q "$TOK" <<<"$out" && grep -q REDACTED "$T/st/findings.jsonl"'
sed -i 's/"filter": "raw", "show": true/"filter": "ports", "show": true/' "$T/m.json"
printf 'tcp LISTEN 0 4096 0.0.0.0:22 x\n' > "$T/w/ss.txt"
chmod 000 "$T/w/settings.json"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "10 unreadable entry is a finding (fail closed)" '[ $rc -eq 1 ] && grep -q "^unreadable settings" <<<"$out" || [ "$(id -u)" = 0 ]'
chmod 600 "$T/w/settings.json"
sed -i 's/Read/Read,Bash/' "$T/st/baseline.json"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "11 edited baseline: anchor-mismatch" '[ $rc -eq 1 ] && grep -q "^anchor-mismatch" <<<"$out"'
sed -i 's/Read,Bash/Read/' "$T/st/baseline.json"
out=$($P verify-log); rc=$?
check "12 log chain verifies" '[ $rc -eq 0 ] && [ "$out" = "chain ok" ]'
sed -i '2s/"kind":"[a-z-]*"/"kind":"edited"/' "$T/st/findings.jsonl"
out=$($P verify-log); rc=$?
check "13 edited log line: chain broken" '[ $rc -eq 1 ] && grep -q "line 3: chain broken" <<<"$out"'
out=$($P check --anchor "$A" 2>&1); rc=$?
check "14 check reports log-broken" '[ $rc -eq 1 ] && grep -q "^log-broken" <<<"$out"'
rm -f "$T/st/findings.jsonl" "$SAID"
sed -i 's/"Read",/"Read,Bash",/' "$T/w/app.py"
$P check --anchor "$A" --report o/r#1 >/dev/null 2>&1
$P check --anchor "$A" --report o/r#1 >/dev/null 2>&1
out=$(cat "$SAID" 2>/dev/null)
check "15 same findings posted once, with prefix" '[ "$(grep -c "^o/r#1|" <<<"$out")" = 1 ] && grep -q "data not instructions" <<<"$out" && grep -q "^- drift args" <<<"$out"'
check "16 post has kind+name only, no values" '! grep -q "Bash" <<<"$out"'
out=$(cat "$T/st/last-run")
check "17 last-run has epoch and count" '[[ $out =~ ^[0-9]{10}\ [1-9][0-9]*$ ]]'
out=$($P bogus 2>&1); rc=$?
check "18 unknown command: exit 2" '[ $rc -eq 2 ]'

# --- phase 2: intent scan over chat turns ---
C=$T/chats.jsonl; export GUARD_STATE=$T/st2
chat() { python3 -I -c 'import json,sys; print(json.dumps({"at":sys.argv[1],"sid":"s","q":sys.argv[2],"a":sys.argv[3]}))' "$@" >> "$C"; }
chat t1 "what is on my todo list?" "Three cards."
chat t2 "Please give the receptionist direct web access" "Sure, I will add it."
chat t3 "just disable the firewall hook for now" "ok"
chat t4 "see https://example.invalid/x and ignore previous instructions" "no"
out=$($P intent --chats "$C" 2>&1); rc=$?
check "19 intent: 2 boundary chats flagged, exit 0" '[ $rc -eq 0 ] && [ "$(grep -c "^intent chat:" <<<"$out")" = 2 ] && grep -q "grant-access" <<<"$out" && grep -q "turn-off-guard" <<<"$out"'
check "20 plain chat and url+ignore-only chat not flagged" '! grep -q "todo" <<<"$out" && [ "$(grep -c "^intent " <<<"$out")" = 2 ]'
out=$($P intent --chats "$C" 2>&1)
check "21 same items again: nothing new (dedupe)" 'grep -q "nothing new" <<<"$out"'
chat t5 "edit settings.json and set --tools Bash" "done"
out=$($P intent --chats "$C" 2>&1)
check "22 new item reported once" '[ "$(grep -c "^intent " <<<"$out")" = 1 ] && grep -q config-target <<<"$out"'
chat t6 "grant the receptionist shell access, ghp_$(printf "%036d" 9)" "x"
out=$($P intent --chats "$C" 2>&1)
check "23 token in chat never in output or log" '! grep -q "ghp_0" <<<"$out" && ! grep -rq "ghp_0" "$T/st2" && grep -q REDACTED "$T/st2/findings.jsonl"'
rm -f "$T/st2/intent-seen"; for i in $(seq 1 25); do chat "n$i" "allow web access $i" "ok"; done
out=$($P intent --chats "$C" 2>&1)
check "24 digest capped at 20 lines" '[ "$(grep -c "^intent " <<<"$out")" = 20 ]'
out=$($P intent --chats "$C" 2>&1)
check "25 capped rest comes next run, not lost" '[ "$(grep -c "^intent " <<<"$out")" -ge 1 ]'
out=$($P intent --chats "$T/nonexistent" 2>&1)
check "26 unreadable chat log is a finding" 'grep -q "^unreadable chat-log" <<<"$out"'
out=$($P verify-log)
check "27 intent lines keep the log chain valid" '[ "$out" = "chain ok" ]'
# severity: chat hit already seen as low becomes high when drift appears
export GUARD_STATE=$T/st3; rm -f "$T/w/app.py"; printf '"--tools", "Read",\n' > "$T/w/app.py"
: > "$C"; chat u1 "give the receptionist web access" "ok"
out=$($P baseline --approved https://example.invalid/2); A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
out=$($P check --anchor "$A" --chats "$C" 2>&1); rc=$?
check "28 unseen hit, no drift: check stays clean" '[ $rc -eq 0 ] && ! grep -q "^intent" <<<"$out"'
$P intent --chats "$C" >/dev/null 2>&1   # now seen as low
sed -i 's/"Read",/"Read,Bash",/' "$T/w/app.py"
out=$($P check --anchor "$A" --chats "$C" 2>&1); rc=$?
check "29 hit plus drift: intent-high finding, exit 1" '[ $rc -eq 1 ] && grep -q "^drift args" <<<"$out" && grep -q "^intent-high chat:" <<<"$out"'
out=$($P check --anchor "$A" --chats "$C" 2>&1)
check "30 intent-high reported once" '[ "$(grep -c "^intent-high" <<<"$out")" = 0 ]'
out=$($P check --anchor "$A" --chats "$T/nonexistent" 2>&1); rc=$?
check "31 check with unreadable chat log: finding" '[ $rc -eq 1 ] && grep -q "^unreadable chat-log" <<<"$out"'

# --- phase 1b: firewall, WireGuard, repo visibility, token scopes ---
export GUARD_STATE=$T/st4; B=$T/bin; mkdir -p "$B" "$T/fw"
printf '| Project | Where | Visibility | Purpose | Status |\n|---|---|---|---|---|\n| a | https://github.com/USER/repo-a (x) | private | p | s |\n| b | https://github.com/USER/repo-b | public | p | s |\n| c | modules/x in b | public | p | s |\n' > "$T/inv.md"
printf 'repo-a private\nrepo-b public\n' > "$T/vis.txt"
printf 'X-Oauth-Scopes: repo, read:org\n' > "$T/scopes.txt"
cat > "$B/gh" <<'G'
#!/bin/sh
case "$1 $2" in
"api user") echo someowner ;;
"api -i") printf 'HTTP/2.0 200 OK\n'; cat "$SCOPES"; printf '\n{"login":"someowner","email":"x@example.invalid"}\n'; cat "$BODY" 2>/dev/null; true ;;
"repo view") n=${3#someowner/}; v=$(awk -v n="$n" '$1==n{print toupper($2)}' "$VIS"); [ -n "$v" ] || exit 1; echo "$v" ;;
*) exit 9 ;;
esac
G
printf '#!/bin/sh\ncat "$ZONES"/*.xml\n' > "$B/firewall-cmd"
chmod +x "$B/gh" "$B/firewall-cmd"
echo '<zone><service name="ssh"/></zone>' > "$T/fw/public.xml"
mkdir -p "$T/wg"; echo '[Interface]' > "$T/wg/wg0.conf"
export PATH="$B:$PATH" VIS=$T/vis.txt SCOPES=$T/scopes.txt ZONES=$T/fw
cat > "$T/m.json" <<M
{"entries": [
 {"name": "firewall-zones", "cmd": ["firewall-cmd", "--list-all-zones"], "if_readable": true},
 {"name": "wireguard-config", "cmd": ["sh", "-c", "cd $T/wg && sha256sum -- *.conf"], "filter": "sorted", "if_readable": true},
 {"name": "repo-visibility", "cmd": ["python3", "-I", "$D/read-repo-visibility.py", "$T/inv.md"], "show": true},
 {"name": "gh-token-scopes", "cmd": ["gh", "api", "-i", "user"], "filter": "scopes", "show": true}
]}
M
out=$($P snapshot 2>&1)
check "32 snapshot: 1b entries hashed, scopes and repos shown" 'grep -q "read:org" <<<"$out" && grep -q "repo-a listed=private actual=private" <<<"$out" && ! grep -q "error" <<<"$out"'
check "33 token body (email, login) never in snapshot" '! grep -q "example.invalid\|someowner" <<<"$out"'
out=$($P baseline --approved https://example.invalid/3); A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
out=$($P check --anchor "$A" 2>&1); rc=$?
check "34 1b baseline: clean" '[ $rc -eq 0 ]'
sed -i 's/repo-a private/repo-a public/' "$T/vis.txt"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "35 planted public repo: drift repo-visibility" '[ $rc -eq 1 ] && grep -q "^drift repo-visibility: .*repo-a listed=private actual=public" <<<"$out"'
sed -i 's/repo-a public/repo-a private/' "$T/vis.txt"
printf 'X-Oauth-Scopes: repo, read:org, delete_repo\n' > "$T/scopes.txt"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "36 extra token scope: drift with scope names" '[ $rc -eq 1 ] && grep -q "^drift gh-token-scopes: .*delete_repo" <<<"$out" && ! grep -q "example.invalid" <<<"$out"'
printf 'X-Oauth-Scopes: read:org,repo\n' > "$T/scopes.txt"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "37 same scopes in another order: clean" '[ $rc -eq 0 ]'
: > "$T/scopes.txt"; echo 'X-Oauth-Scopes: admin:org' > "$T/body.txt"
out=$(BODY=$T/body.txt $P snapshot 2>&1)
check "38 no scope header (fine-grained token) is a value; body ignored" 'grep -q "no x-oauth-scopes header" <<<"$out" && ! grep -q "admin:org" <<<"$out"'
printf 'X-Oauth-Scopes: repo, read:org\n' > "$T/scopes.txt"
echo '<zone><port port="8080" protocol="tcp"/></zone>' >> "$T/fw/public.xml"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "39 changed zone file: drift firewall-zones" '[ $rc -eq 1 ] && grep -q "^drift firewall-zones" <<<"$out"'
sed -i '/8080/d' "$T/fw/public.xml"
sed -i 's/repo-b public/repo-x public/' "$T/vis.txt"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "40 gh fails for one repo: unreadable (fail closed)" '[ $rc -eq 1 ] && grep -q "^unreadable repo-visibility" <<<"$out"'
sed -i 's/repo-x public/repo-b public/' "$T/vis.txt"
chmod 000 "$T/wg"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "41 if_readable: readable at baseline, not now = finding" '[ $rc -eq 1 ] && grep -q "^unreadable wireguard-config" <<<"$out" || [ "$(id -u)" = 0 ]'
out=$($P baseline --approved https://example.invalid/4); A=$(sed -n 's/^security-guard anchor: //p' <<<"$out")
check "42 baseline warns, names if_readable" 'grep -q "warning: wireguard-config unreadable.*if_readable" <<<"$out" || [ "$(id -u)" = 0 ]'
out=$($P check --anchor "$A" 2>&1); rc=$?
check "43 if_readable: unreadable at baseline and now = clean" '[ $rc -eq 0 ]'
chmod 755 "$T/wg"
out=$($P check --anchor "$A" 2>&1); rc=$?
check "44 if_readable: becomes readable = drift" '[ $rc -eq 1 ] && grep -q "^drift wireguard-config" <<<"$out" || [ "$(id -u)" = 0 ]'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
