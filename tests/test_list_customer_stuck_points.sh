#!/bin/bash
# Test for tools/list-customer-stuck-points (#3772): fake gh with 4 comments.
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat >"$T/gh" <<'EOT'
#!/bin/bash
echo "$*" >"$(dirname "$0")/args"
[ -e "$(dirname "$0")/fail" ] && exit 1
if [ -e "$(dirname "$0")/none" ]; then echo '[{"id":5,"body":"thanks"}]'; exit 0; fi
cat <<'J'
[{"id":101,"body":"Stuck at step 3.\nI saw this message, in my words:\nit says no route to 203.0.113.5 now"},
 {"id":102,"body":"Stuck at step .\nI saw this message, in my words:\nnothing"},
 {"id":103,"body":"hello, a question"},
 {"id":104,"body":"Stuck at step 7.\nI saw this message, in my words:\n@@KEYLINE@@\nthe disk is full"}]
J
EOT
# Build the key header here so the leak scan never sees a literal one.
sed -i "s/@@KEYLINE@@/-----BEGIN OPENSSH PRIVATE"" KEY-----/" "$T/gh"
chmod +x "$T/gh"; export GH_CMD="$T/gh"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
X="$D/tools/list-customer-stuck-points"
python3 -I "$X" o/r#42 --card 1199 >"$T/out" 2>"$T/err"; RC=$?
chk "exit 0" "[ $RC = 0 ]"
chk "exactly two rows" "[ \$(wc -l <'$T/out') = 2 ]"
chk "row 1 exact, ip redacted" "[ \"\$(sed -n 1p '$T/out')\" = '{\"key\": \"SP-101\", \"kind\": \"stuck-point\", \"fact\": \"step 3: it says no route to [redacted] now\", \"source\": \"o/r#42\", \"card\": 1199}' ]"
chk "row 2 key and key line redacted" "sed -n 2p '$T/out' | grep -q 'SP-104.*step 7: \[redacted\]., ' && ! grep -q 'BEGIN' '$T/out'"
chk "no-step comment: one skip line, no row" "[ \$(wc -l <'$T/err') = 1 ] && grep -q 102 '$T/err' && ! grep -q SP-102 '$T/out'"
chk "gh asked for that issue only" "grep -q 'repos/o/r/issues/42/comments' '$T/args'"
touch "$T/none"; python3 -I "$X" o/r#42 >"$T/out" 2>&1
chk "no stuck comment: nothing, exit 0" "[ \$? = 0 ] && [ ! -s '$T/out' ]"
rm "$T/none"; touch "$T/fail"
chk "gh failure exits 1" "python3 -I '$X' o/r#42 >/dev/null 2>&1; [ \$? = 1 ]"
chk "bad ref exits 2" "python3 -I '$X' nonsense >/dev/null 2>&1; [ \$? = 2 ]"
# --from FILE (#4419): two refs, each with its card
rm "$T/fail"; umask 077
printf '# refs\no/r#42 1199\n\no/s#7 2000\n' >"$T/list"
python3 -I "$X" --from "$T/list" >"$T/out" 2>/dev/null; RC=$?
chk "from: exit 0, rows of both refs (2+2)" "[ $RC = 0 ] && [ \$(wc -l <'$T/out') = 4 ]"
chk "from: each ref with its card" "grep -c '\"source\": \"o/r#42\".*\"card\": 1199' '$T/out' | grep -qx 2 && grep -c '\"source\": \"o/s#7\".*\"card\": 2000' '$T/out' | grep -qx 2"
python3 -I "$X" --from "$T/nofile" >"$T/out" 2>&1
chk "from: missing file prints nothing, exit 0" "[ \$? = 0 ] && [ ! -s '$T/out' ]"
ln -s "$T/list" "$T/lnk"
chk "from: symlink exits 2" "python3 -I '$X' --from '$T/lnk' >/dev/null 2>&1; [ \$? = 2 ]"
cp "$T/list" "$T/open"; chmod 664 "$T/open"
chk "from: group-writable exits 2" "python3 -I '$X' --from '$T/open' >/dev/null 2>&1; [ \$? = 2 ]"
touch "$T/fail"
chk "from: every ref fails exits 1" "python3 -I '$X' --from '$T/list' >/dev/null 2>&1; [ \$? = 1 ]"
rm "$T/fail"
printf 'bad line\no/r#42 1199\n' >"$T/half"
chk "from: one bad line, other ref still prints, exit 0" "python3 -I '$X' --from '$T/half' 2>/dev/null | wc -l | grep -qx 2"
# #4532: whole key block, no-END block, PuTTY block, IPv6, a time
python3 -I - "$T" <<'PY'
import json, subprocess, sys, os
t = sys.argv[1]
k = os.path.join(t, "k")
subprocess.run(["ssh-keygen", "-q", "-t", "rsa", "-b", "2048", "-N", "", "-f", k], check=True)
key = open(k).read().strip()
body = key.splitlines()
W = "Stuck at step %d.\nI saw this message, in my words:\n"
c = [
 {"id": 201, "body": W % 4 + "before\n" + key + "\nafter 2001:db8::1 at 13:21:31"},
 {"id": 202, "body": W % 5 + "before\n" + "\n".join(body[:-1]) + "\nstill key"},
 {"id": 203, "body": W % 6 + "x\nPuTTY-User-Key-File-3: ssh-ed25519\nPrivate-Lines: 1\nAAAAsecretpriv\nPrivate-MAC: ab\ntail"},
 {"id": 204, "body": W % 8 + "a 2001:0db8:0000:0000:0000:ff00:0042:8329 b fe80::1 c"},
]
json.dump(c, open(os.path.join(t, "k.json"), "w"))
open(os.path.join(t, "keylines"), "w").write("\n".join(body[1:-1]))
PY
printf '#!/bin/bash\ncat "%s/k.json"\n' "$T" >"$T/gh2"; chmod +x "$T/gh2"
GH_CMD="$T/gh2" python3 -I "$X" o/r#9 >"$T/o2" 2>&1
chk "key: no body line, no header in any row" "! grep -qFf '$T/keylines' '$T/o2' && ! grep -q 'BEGIN\|END' '$T/o2'"
chk "key with END: words before and after kept" "grep 'SP-201' '$T/o2' | grep -q 'step 4: before \[redacted\] after \[redacted\] at 13:21:31'"
chk "key without END: redacted to the end" "grep -q 'SP-202.*step 5: before \[redacted\]., ' '$T/o2'"
chk "PuTTY block redacted, tail kept" "grep -q 'SP-203.*step 6: x \[redacted\] tail' '$T/o2' && ! grep -q secretpriv '$T/o2'"
chk "IPv6 full and :: forms redacted" "grep -q 'SP-204.*step 8: a \[redacted\] b \[redacted\] c' '$T/o2'"
echo "$P passed, $F failed"; [ $F = 0 ]
