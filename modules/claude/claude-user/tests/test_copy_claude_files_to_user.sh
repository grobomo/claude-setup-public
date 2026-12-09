#!/bin/sh
# Tests copy-claude-files-to-user.sh. Run as root in a THROWAWAY
# container (CI: almalinux:10, debian:12). It creates accounts.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/copy-claude-files-to-user.sh
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
command -v ssh-keygen >/dev/null || { echo "needs ssh-keygen (openssh client)"; exit 2; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
useradd -m -U -s /bin/sh boss; useradd -m -U -s /bin/sh claude; chmod 700 /home/boss /home/claude
B=/home/boss
mkdir -p $B/claude-setup/tools $B/.config/claude-setup $B/.config/systemd/user/timers.target.wants \
  $B/.claude/projects/-home-boss-claude-setup/memory $B/.claude/projects/-home-boss--local-share-x \
  $B/.claude/projects/-home-bossy $B/.local/share/claude/versions $B/.local/bin $B/.ssh
echo "tool" > $B/claude-setup/tools/t
echo "SNAPSHOT_LOCAL_ROOT=/home/boss/claude-setup-private/server" > $B/.config/claude-setup/snapshot.env
echo "X=/home/bossy/keep" >> $B/.config/claude-setup/snapshot.env
printf '[Service]\nExecStart=/bin/sh /home/boss/claude-setup/x.sh\n' > $B/.config/systemd/user/w.service
printf '[Timer]\n' > $B/.config/systemd/user/w.timer
ln -s $B/.config/systemd/user/w.timer $B/.config/systemd/user/timers.target.wants/w.timer
echo '{"hooks": "python3 /home/boss/claude-setup/h.py"}' > $B/.claude/settings.json
echo "a memory" > $B/.claude/projects/-home-boss-claude-setup/memory/m.md
echo bin > $B/.local/share/claude/versions/2.1; ln -s $B/.local/share/claude/versions/2.1 $B/.local/bin/claude-native
echo key > $B/.ssh/id_ed25519_vps2
printf 'Host mine\n    User boss\nHost vps2\n    HostName 203.0.113.5\n    User deploy\n    IdentityFile ~/.ssh/id_ed25519_vps2\nHost other\n    User x\n' > $B/.ssh/config
# known_hosts: vps2 (203.0.113.5) + another host, hashed like
# HashKnownHosts=yes; only the vps2 line may be copied.
ssh-keygen -q -t ed25519 -N '' -f /tmp/hk1; ssh-keygen -q -t ed25519 -N '' -f /tmp/hk2
echo "203.0.113.5 $(cut -d' ' -f1,2 /tmp/hk1.pub)" > $B/.ssh/known_hosts
echo "198.51.100.7 $(cut -d' ' -f1,2 /tmp/hk2.pub)" >> $B/.ssh/known_hosts
ssh-keygen -q -H -f $B/.ssh/known_hosts >/dev/null 2>&1; rm -f $B/.ssh/known_hosts.old
chown -R boss:boss $B

out=$(sh "$S" boss 2>&1); rc=$?
C=/home/claude
check "1 copies: exit 0, OK box, files there, owned by claude" '[ $rc -eq 0 ] && echo "$out" | grep -q "OK:" && [ "$(cat $C/claude-setup/tools/t)" = tool ] && [ -z "$(find $C ! -user claude)" ]'
check "2 home path fixed in config; longer names (bossy) untouched" 'grep -q "^SNAPSHOT_LOCAL_ROOT=/home/claude/claude-setup-private/server$" $C/.config/claude-setup/snapshot.env && grep -q "^X=/home/bossy/keep$" $C/.config/claude-setup/snapshot.env && grep -q "/home/claude/claude-setup/x.sh" $C/.config/systemd/user/w.service && grep -q "/home/claude/claude-setup/h.py" $C/.claude/settings.json'
check "3 symlinks re-pointed (claude-native, timers.target.wants)" '[ "$(readlink $C/.local/bin/claude-native)" = $C/.local/share/claude/versions/2.1 ] && [ "$(readlink $C/.config/systemd/user/timers.target.wants/w.timer)" = $C/.config/systemd/user/w.timer ]'
check "4 project folders renamed, memory kept; other user folder (bossy) kept" '[ "$(cat $C/.claude/projects/-home-claude-claude-setup/memory/m.md)" = "a memory" ] && [ -d $C/.claude/projects/-home-claude--local-share-x ] && [ ! -e $C/.claude/projects/-home-boss-claude-setup ] && [ -d $C/.claude/projects/-home-bossy ]'
check "5 ssh: only the vps2 block, key 600" '[ "$(grep -c "^Host" $C/.ssh/config)" = 1 ] && grep -q "User deploy" $C/.ssh/config && ! grep -q "User boss" $C/.ssh/config && [ "$(stat -c %a $C/.ssh/id_ed25519_vps2)" = 600 ]'
kh() { ssh-keygen -F "$1" -f $C/.ssh/known_hosts | grep -vc '^#'; }
check "11 known_hosts: only vps2 host key, owned by claude" '[ "$(kh 203.0.113.5)" = 1 ] && [ "$(kh 198.51.100.7)" = 0 ] && [ "$(wc -l < $C/.ssh/known_hosts)" = 1 ] && [ "$(stat -c %U:%a $C/.ssh/known_hosts)" = claude:600 ]'
check "6 admin copies untouched" '[ "$(cat $B/.config/claude-setup/snapshot.env | head -1)" = "SNAPSHOT_LOCAL_ROOT=/home/boss/claude-setup-private/server" ] && [ -d $B/.claude/projects/-home-boss-claude-setup ] && [ -z "$(find $B ! -user boss)" ]'
T=$(dirname "$S")/templates/home
# same bytes; cksum (coreutils), as cmp (diffutils) is missing in
# the minimal almalinux:10 image (CI failure 2026-12-09).
same() { [ "$(cksum < "$1")" = "$(cksum < "$2")" ]; }
check "13 default dotfiles = templates, verbatim, owned by claude" 'same $T/tmux.conf $C/.tmux.conf && same $T/bashrc.d/new.sh $C/.bashrc.d/new.sh && [ "$(stat -c %U $C/.bashrc.d/new.sh)" = claude ]'
echo "mine" > $C/.tmux.conf
out=$(sh "$S" boss 2>&1); rc=$?
check "7 second run refused (would overwrite newer files)" '[ $rc -eq 1 ] && echo "$out" | grep -q -- "--refresh"'
out=$(sh "$S" boss claude --refresh 2>&1); rc=$?
check "8 --refresh: copies again, ssh block not doubled" '[ $rc -eq 0 ] && [ "$(grep -c "^Host" $C/.ssh/config)" = 1 ]'
check "14 --refresh: user's edited ~/.tmux.conf kept" '[ "$(cat $C/.tmux.conf)" = mine ] && echo "$out" | grep -q "template kept"'
check "12 --refresh: known_hosts entry not doubled" '[ "$(wc -l < $C/.ssh/known_hosts)" = 1 ]'
out=$(sh "$S" 2>&1); rc=$?
check "9 no admin given: usage (exit 2)" '[ $rc -eq 2 ]'
out=$(sh "$S" boss nobody9 2>&1); rc=$?
check "10 Claude account missing: exit 1" '[ $rc -eq 1 ] && echo "$out" | grep -q create-claude-user'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
