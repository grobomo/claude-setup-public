#!/bin/sh
# Tests remove-admin-claude-copies.sh (#807). Run as root in a
# THROWAWAY container (CI: almalinux:10, debian:12). It creates
# accounts and writes /etc/claude-sudo-window.conf.
# Refusals run before the mode matters, so tests 3-5 use "check": a
# broken guard there cannot delete the fixture for later tests.
# Local rootless podman on some hosts cannot exec the fake systemctl
# (lesson 694): test 5 fails there; CI is the judge for it.
# shellcheck disable=SC2016,SC2034,SC2086
S=$(cd "$(dirname "$0")/.." && pwd)/remove-admin-claude-copies.sh
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# Own account names: earlier tests in the same CI job leave "boss" and
# "claude" behind, with an enabled w.timer (that broke CI run 49838048541).
useradd -m -U -s /bin/sh rmboss; useradd -m -U -s /bin/sh rmclaude
B=/home/rmboss; C=/home/rmclaude
printf 'USER=rmboss\nPLANUSER=rmclaude\n' > /etc/claude-sudo-window.conf
# fake systemctl: a unit is active when its name is in $F/active
F=$(mktemp -d); trap 'rm -rf "$F"' EXIT; export ACT="$F/active"; : > "$ACT"
printf '#!/bin/sh\nfor a; do u=$a; done\ngrep -qx "$u" "$ACT"\n' > "$F/systemctl"
chmod +x "$F/systemctl"; export PATH="$F:$PATH"

# Both homes get the same files (as after the copy, plan step 2).
for h in $B $C; do
  mkdir -p $h/claude-setup/personal $h/.claude $h/.config/gh $h/.config/systemd/user \
    $h/.local/bin $h/.local/share/claude/versions $h/.ssh
  echo alias > $h/claude-setup/personal/aliases.sh
  echo '{}' > $h/.claude/settings.json; echo token > $h/.config/gh/hosts.yml
  printf '[Service]\n' > $h/.config/systemd/user/w.service
  echo bin > $h/.local/share/claude/versions/2.1
  ln -s $h/.local/share/claude/versions/2.1 $h/.local/bin/claude-native
  echo key > $h/.ssh/id_ed25519_vps2
done
echo "# admin's own" > $B/.bashrc; echo "Host mine" > $B/.ssh/config
gone() { for i in claude-setup .claude .config/gh .config/systemd/user .local/bin/claude-native .local/share/claude .ssh/id_ed25519_vps2; do { [ -e "$1/$i" ] || [ -L "$1/$i" ]; } && return 1; done; return 0; }
kept() { [ "$(cat $C/.config/gh/hosts.yml)" = token ] && [ "$(cat $C/claude-setup/personal/aliases.sh)" = alias ] && [ -L $C/.local/bin/claude-native ]; }

out=$(sh "$S" bogus 2>&1); rc=$?
check "1 unknown mode: usage, exit 2" '[ $rc -eq 2 ] && echo "$out" | grep -q Usage'
out=$(sh "$S" 2>&1); rc=$?
check "2 check (default, accounts from gsu conf): sizes, nothing removed" '[ $rc -eq 0 ] && echo "$out" | grep -q "Admin rmboss (/home/rmboss), Claude rmclaude" && echo "$out" | grep -qE "^~/.config/gh  [0-9.]+[KMG]?$" && echo "$out" | grep -q "^~/claude-setup-private  absent$" && [ -f $B/.config/gh/hosts.yml ]'

mv $C/.config/gh $F/gh
out=$(sh "$S" check 2>&1); rc=$?
check "3 Claude's copy missing: refused, exit 2, nothing removed" '[ $rc -eq 2 ] && echo "$out" | grep -q "no rollback left" && [ -f $B/.claude/settings.json ]'
mv $F/gh $C/.config/gh

mkdir $B/.config/systemd/user/default.target.wants
ln -s ../w.service $B/.config/systemd/user/default.target.wants/w.service
out=$(sh "$S" check 2>&1); rc=$?
check "4 admin unit enabled: refused, nothing removed" '[ $rc -eq 2 ] && echo "$out" | grep -q "still enabled" && [ -f $B/.claude/settings.json ]'
rm -r $B/.config/systemd/user/default.target.wants
echo w.service > "$ACT"
out=$(sh "$S" check 2>&1); rc=$?
check "5 admin unit active: refused, nothing removed" '[ $rc -eq 2 ] && echo "$out" | grep -q "still active: w.service" && [ -f $B/.claude/settings.json ]'
: > "$ACT"

useradd -M -d $C -s /bin/sh rmtwin
out=$(sh "$S" apply rmtwin rmclaude 2>&1); rc=$?
check "6 ADMIN home = Claude's home: refused, Claude's files kept" '[ $rc -eq 2 ] && echo "$out" | grep -q "home is NAME" && kept'
out=$(sh "$S" apply rmclaude rmclaude 2>&1); rc=$?
check "7 ADMIN = NAME: refused" '[ $rc -eq 2 ] && kept'

# ~/.config of the admin is a symlink into Claude's ~/.config: the
# rm of ~/.config/gh would delete CLAUDE's token (the realpath check).
mv $B/.config $F/bossconfig; ln -s $C/.config $B/.config
out=$(sh "$S" apply 2>&1); rc=$?
check "8 item folder outside admin home (realpath): refused, Claude's kept" '[ $rc -eq 2 ] && echo "$out" | grep -q "outside /home/rmboss" && kept && [ -f $B/.claude/settings.json ]'
rm $B/.config; mv $F/bossconfig $B/.config

mkdir $B/.bashrc.d; ln -s $B/claude-setup/personal/aliases.sh $B/.bashrc.d/aliases.sh
out=$(sh "$S" check 2>&1); rc=$?
check "9 symlink guard: check lists the shell link, exit 0" '[ $rc -eq 0 ] && echo "$out" | grep -q "SYMLINK into an item: ~/.bashrc.d/aliases.sh->~/claude-setup"'
out=$(sh "$S" apply 2>&1); rc=$?
check "10 symlink guard: apply refused, nothing removed" '[ $rc -eq 2 ] && [ -f $B/claude-setup/personal/aliases.sh ] && [ -f $B/.claude/settings.json ]'
rm $B/.bashrc.d/aliases.sh; cp $C/claude-setup/personal/aliases.sh $B/.bashrc.d/aliases.sh

out=$(sh "$S" apply 2>&1); rc=$?
check "11 apply: exit 0, all items absent in the after-check" '[ $rc -eq 0 ] && echo "$out" | grep -q "OK: admin copies removed" && gone $B && [ -z "$(echo "$out" | sed -n "/^After:/,\$p" | grep "^~/" | grep -v "  absent$")" ]'
check "12 apply: Claude's files and admin's other files kept" 'kept && [ -f $B/.bashrc ] && [ -f $B/.ssh/config ] && [ -f $B/.bashrc.d/aliases.sh ] && [ -f $C/.ssh/id_ed25519_vps2 ]'
out=$(sh "$S" apply 2>&1); rc=$?
check "13 rerun is idempotent: exit 0, all absent" '[ $rc -eq 0 ] && gone $B && kept'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
