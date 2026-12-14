#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/write-gsu-install-plan (#293). Builds a throwaway
# git checkout (module copied from this tree, plus an origin/main
# ref), writes a plan, then RUNS the plan lines unchanged as fake
# root in a user namespace (unshare -Urm) with a private tmpfs on
# /usr/local, so nothing on the real server changes. The mini runner
# does what gsu does: pin each gsu-file by sha256, then run each
# gsu-run line with "sh -c" in a clean env, first failure stops.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=$D/tools/write-gsu-install-plan
M=modules/claude/sudo-window
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }

# a checkout whose HEAD is on origin/main
C=$T/co
mkdir -p "$C/$M/shell"
for f in claude-sudo-window.sh install-claude-sudo-window.sh \
  shell/claude-sudo-window-commands.sh shell/user-shortcuts.sh; do
  cp "$D/$M/$f" "$C/$M/$f"
done
g() { git -C "$C" -c user.name=t -c user.email=t@x "$@"; }
g init -q && g add -A && g commit -qm base && g update-ref refs/remotes/origin/main HEAD

out=$("$W" "$C" 2>&1); rc=$?
printf '%s\n' "$out" > "$T/plan.md"
t "1 merged clean checkout: plan written" '[ $rc -eq 0 ] && grep -q "^# Update gsu to v" "$T/plan.md"'
hash_ok() { grep -qx "\$ gsu-file $1 $(sha256sum "$C/$M/$2" | cut -d" " -f1) $C/$M/$2" "$T/plan.md"; }
t "2 three gsu-file pins, right hashes" 'hash_ok tool claude-sudo-window.sh && hash_ok cmds shell/claude-sudo-window-commands.sh && hash_ok keys shell/user-shortcuts.sh'
# every gsu-file line passes gsu's own format check (NAME, SHA, /PATH)
t "3 gsu-file lines in gsu's format" '[ "$(grep -c "^\$ gsu-file " "$T/plan.md")" = 3 ] && ! grep "^\$ gsu-file " "$T/plan.md" | grep -vqE "^\\$ gsu-file [A-Za-z0-9._-]{1,64} [0-9a-f]{64} /[^ ]+$"'
t "4 only gsu-file / gsu-run steps, no sudo, no cp" '! grep "^\$ " "$T/plan.md" | grep -vqE "^\\$ gsu-(file|run) " && ! grep -qE "^\\$ gsu-run (cp|mv) " "$T/plan.md"'
# drift guard: same targets as the real installer
I=$D/$M/install-claude-sudo-window.sh
bin=$(sed -n 's/^BIN=//p' "$I"); share=$(sed -n 's/^SHARE=//p' "$I")
t "5 targets match install-claude-sudo-window.sh" 'grep -q "\$GSU_FILES/tool $bin\$" "$T/plan.md" && grep -q "\$GSU_FILES/cmds $share/commands.sh\$" "$T/plan.md" && grep -q "\$GSU_FILES/keys $share/user-shortcuts.sh\$" "$T/plan.md" && grep -q "CMDS=\$SHARE/commands.sh" "$I" && grep -q "user-shortcuts.sh\" \"\$SHARE/user-shortcuts.sh\"" "$I"'

# refusals
echo "# local edit" >> "$C/$M/shell/user-shortcuts.sh"
out=$("$W" "$C" 2>&1); rc=$?
t "6 uncommitted change in module: refused" '[ $rc -eq 1 ] && [[ $out == *"uncommitted"* ]]'
g checkout -q -- "$M"; touch "$C/$M/extra.sh"
out=$("$W" "$C" 2>&1); rc=$?
t "7 untracked file in module: refused" '[ $rc -eq 1 ] && [[ $out == *"uncommitted"* ]]'
rm "$C/$M/extra.sh"
g commit -q --allow-empty -m "not merged"
out=$("$W" "$C" 2>&1); rc=$?
t "8 HEAD not on origin/main: refused" '[ $rc -eq 1 ] && [[ $out == *"not on origin/main"* ]]'
g reset -q --hard HEAD~1
out=$(REF=origin/nope "$W" "$C" 2>&1); rc=$?
t "9 missing REF: refused" '[ $rc -eq 1 ] && [[ $out == *"git fetch"* ]]'
mkdir "$T/a b"; cp -r "$C" "$T/a b/co"
out=$("$W" "$T/a b/co" 2>&1); rc=$?
t "10 path with a space: refused" '[ $rc -eq 1 ] && [[ $out == *"white space"* ]]'
out=$("$W" "$C" 2>&1); rc=$?
t "11 back on main: accepted again" '[ $rc -eq 0 ]'

# run the plan as fake root; an OLD tool is running while it is replaced
if ! unshare -Urm true 2>/dev/null; then
  echo "SKIP 12-15: no user namespaces here"
else
  cat > "$T/run.sh" <<'EOF'
#!/bin/bash
# $1 plan, $2 work dir, $3 old tool output file
set -u
P=$1 F=$2/files; mkdir -p "$F"
mount -t tmpfs none /usr/local
mkdir -p /usr/local/sbin
# old tool: sleeps, then prints; must finish from its OLD bytes
printf '#!/bin/bash\nsleep 2\necho OLD-TOOL-FINISHED\n' > /usr/local/sbin/claude-sudo-window
bash /usr/local/sbin/claude-sudo-window > "$3" 2>&1 & old=$!
sleep 0.5
while read -r _ _ n h p; do
  cat -- "$p" > "$F/$n"
  [ "$(sha256sum "$F/$n" | cut -d' ' -f1)" = "$h" ] || { echo "PIN FAIL $n"; exit 3; }
done < <(grep '^\$ gsu-file ' "$P")
while IFS= read -r l; do
  env -i -C / PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root GSU_FILES="$F" sh -c "${l#\$ gsu-run }" \
    || { echo "STEP FAIL: $l"; exit 4; }
done < <(grep '^\$ gsu-run ' "$P")
wait "$old"
stat -c '%n %U %a' /usr/local/sbin/claude-sudo-window /usr/local/share/claude-sudo-window /usr/local/share/claude-sudo-window/*.sh
cmp /usr/local/sbin/claude-sudo-window "$F/tool" && echo SAME-TOOL
EOF
  "$W" "$C" > "$T/plan.md"
  out=$(unshare -Urm bash "$T/run.sh" "$T/plan.md" "$T/w" "$T/old.out" 2>&1); rc=$?
  t "12 plan runs as root: every step ok" '[ $rc -eq 0 ] && [[ $out == *SAME-TOOL* ]] && [[ $out == *"VER=v"* ]]'
  t "13 modes: tool 755, share dir 755, .sh 644, all root" '[[ $out == *"/usr/local/sbin/claude-sudo-window root 755"* ]] && [[ $out == *"/usr/local/share/claude-sudo-window root 755"* ]] && [[ $out == *"commands.sh root 644"* ]] && [[ $out == *"user-shortcuts.sh root 644"* ]]'
  t "14 running old tool finished from its old bytes" '[ "$(cat "$T/old.out")" = OLD-TOOL-FINISHED ]'
  # a file changed after the plan was written: the pin catches it
  "$W" "$C" > "$T/plan2.md"; echo "# later" >> "$C/$M/claude-sudo-window.sh"
  out=$(unshare -Urm bash "$T/run.sh" "$T/plan2.md" "$T/w2" "$T/old2.out" 2>&1); rc=$?
  t "15 file changed after plan: pin refuses" '[ $rc -eq 3 ] && [[ $out == *"PIN FAIL tool"* ]]'
  g checkout -q -- "$M"
fi
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
