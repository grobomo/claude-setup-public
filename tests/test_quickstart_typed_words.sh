#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4465 (of #1199): every word the guide says to type is named in
# the Always paste rule, and the step 10 end words (/exit, exit)
# leave Claude then tmux, so step 11 boxes run at the VPS prompt.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
f=0
bad() { echo "FAIL $1"; f=1; }
rule=$(grep -m1 '^- Always paste' "$Q")
[ -n "$rule" ] || { echo "FAIL no Always paste rule"; exit 1; }
# (a) each backticked word after 'type' (step 5 aside)
words=$(awk '/^### Step 5:/{k=1;next} /^### Step 6:/{k=0} !k' "$Q" |
  grep -v '^- Always paste' | grep -o 'type `[^`]*`' |
  sed 's/^type `//;s/`$//' | sort -u)
for w in $words; do
  case $rule in *"\`$w\`"*|*" $w,"*|*" $w "*) ;; *) bad "rule does not name: $w";; esac
done
# (b) one stream of typed lines through nested shells
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.local/bin"
LOG=$T/claude.log
cat > "$T/home/.local/bin/claude" <<EOS
#!/usr/bin/env bash
while IFS= read -r l; do
  [ "\$l" = /exit ] && exit 0
  echo "\$l" >> "$LOG"
done
EOS
chmod +x "$T/home/.local/bin/claude"
: > "$LOG"
s10=$(grep -n '^### Step 10:' "$Q" | cut -d: -f1)
e=$(awk -v s="$s10" 'NR>s && /^### Step 11:/{print NR;exit}' "$Q")
endline=$(sed -n "${s10},${e}p" "$Q" | grep -m1 'type `/exit` and tap Enter to leave Claude, then type `exit`')
[ -n "$endline" ] || bad "step 10 does not end with /exit then exit"
b11=$(awk '/^### Step 11:/{k=1;next} /^##/{k=0} k' "$Q" | grep -E '^(rm -rf|hash -r$)')
OUT=$T/outer.log; : > "$OUT"
export OUT
{
  echo 'echo "L$SHLVL" >> "$OUT"'     # the outer shell
  echo 'bash'                          # stand-in for tmux
  echo "HOME=$T/home PATH=$T/home/.local/bin:\$PATH claude"
  echo '/exit'
  echo 'exit'
  echo 'echo "L$SHLVL" >> "$OUT"'      # back in the outer shell
  printf '%s\n' "$b11" | sed 's/^.*$/echo "L$SHLVL" >> "$OUT"/'
} > "$T/stream"
cat "$T/stream" | bash > "$T/out" 2>&1
[ ! -s "$LOG" ] || bad "claude stand-in got lines: $(head -1 "$LOG")"
n=$(sort -u "$OUT" | wc -l); n11=$(printf '%s\n' "$b11" | grep -c .)
[ "$n" = 1 ] && [ "$(wc -l < "$OUT")" = $((n11 + 2)) ] || bad "step 11 boxes did not all run in the outer shell: $(tr '\n' ' ' < "$OUT")"
[ $f = 0 ] && echo "ok quickstart typed words and step 10 end"
exit $f
