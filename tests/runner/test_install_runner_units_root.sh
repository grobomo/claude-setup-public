#!/bin/bash
# shellcheck disable=SC2015 # ok/bad return 0: A && ok || bad is safe
# #3301: install-runner-units-root.sh, run unprivileged with ROOT
# set, fake systemctl and getent on PATH, a copy of the script and
# drafts in a temp folder. Never runs sudo.
set -u
src=$(cd "$(dirname "$0")/../.." && pwd)/modules/runner
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
mkdir -p "$t/bin" "$t/m"
cp "$src/install-runner-units-root.sh" "$src/runner.service.draft" \
  "$src/runner.timer.draft" "$t/m/"
S=$t/m/install-runner-units-root.sh
printf '#!/bin/sh\ntouch %s/sudo-ran\n' "$t" > "$t/bin/sudo"
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$t" > "$t/bin/systemctl"
cat > "$t/bin/getent" <<G
#!/bin/sh
case \$2 in
  mgr) echo 'mgr:x:1001:1001::/home/mgr:/bin/bash' ;;
  odd) echo 'odd:x:1002:1002::/srv/odd:/bin/bash' ;;
  *) exit 2 ;;
esac
G
chmod +x "$t/bin/"*
run() { # ROOT dir, args...
  local r=$1; shift
  : > "$t/sc.log"
  o=$(PATH="$t/bin:$PATH" ROOT="$r" SYSTEMCTL="$t/bin/systemctl" \
    sh "$S" "$@" 2>&1); rc=$?
}
nosudo() { [ -e "$t/sudo-ran" ] && bad "$1: sudo ran" || true; }
# 1. Install.
R1=$t/r1; mkdir -p "$R1"
run "$R1" mgr
U=$R1/etc/systemd/system
[ $rc -eq 0 ] && ok "install exit 0" || bad "install rc $rc: $o"
grep -qx 'User=mgr' "$U/runner.service" && ok "User=mgr" || bad "no User=mgr"
grep -qx 'Environment=HOME=/home/mgr' "$U/runner.service" \
  && ok "HOME=/home/mgr" || bad "no HOME"
grep -qw USER "$U/runner.service" "$U/runner.timer" \
  && bad "USER left" || ok "no USER left"
for u in runner.service runner.timer; do
  [ "$(stat -c %a "$U/$u")" = 644 ] && ok "$u mode 644" || bad "$u mode"
done
[ "$(head -2 "$t/sc.log")" = "daemon-reload
enable --now runner.timer" ] && ok "log: reload then enable" \
  || bad "log: $(cat "$t/sc.log")"
[ -n "$(find "$U" -name '.runner.*')" ] && bad "temp file left" || ok "no temp left"
run "$R1" mgr
[ $rc -eq 0 ] && ok "re-run exit 0" || bad "re-run rc $rc"
nosudo install
# 2. Draft without KillMode=process.
sed -i '/^KillMode=process$/d' "$t/m/runner.service.draft"
R2=$t/r2; mkdir -p "$R2"
run "$R2" mgr
[ $rc -eq 1 ] && grep -q 'lacks KillMode=process' <<<"$o" \
  && ok "refuses without KillMode" || bad "KillMode: rc $rc $o"
[ -z "$(find "$R2" -type f)" ] && ok "nothing written" || bad "wrote files"
[ -s "$t/sc.log" ] && bad "systemctl ran" || ok "no systemctl"
cp "$src/runner.service.draft" "$t/m/"
nosudo killmode
# 3. Bad names.
for n in 'root;x' '../x' 'nobody1' 'odd'; do
  R3=$t/r3; rm -rf "$R3"; mkdir -p "$R3"
  run "$R3" "$n"
  [ $rc -eq 2 ] && [ ! -s "$t/sc.log" ] && [ ! -e "$R3/etc" ] \
    && ok "refuses name $n" || bad "name $n: rc $rc $o"
  nosudo "name $n"
done
# 4. Symlink at the unit path.
R4=$t/r4; mkdir -p "$R4/etc/systemd/system"
echo keep > "$t/target"
ln -s "$t/target" "$R4/etc/systemd/system/runner.timer"
run "$R4" mgr
[ $rc -eq 1 ] && grep -q symlink <<<"$o" && ok "refuses symlink" \
  || bad "symlink: rc $rc $o"
[ "$(cat "$t/target")" = keep ] && ok "target unchanged" || bad "target changed"
[ -s "$t/sc.log" ] && bad "systemctl ran on symlink" || ok "no systemctl"
nosudo symlink
# 5. Undo.
run "$R1" mgr --undo
[ $rc -eq 0 ] && ok "undo exit 0" || bad "undo rc $rc: $o"
[ ! -e "$U/runner.service" ] && [ ! -e "$U/runner.timer" ] \
  && ok "undo removed units" || bad "units left"
grep -qx 'disable --now runner.timer' "$t/sc.log" && ok "log: disable" \
  || bad "no disable: $(cat "$t/sc.log")"
grep -qx 'daemon-reload' "$t/sc.log" && ok "log: reload" || bad "no reload"
nosudo undo
# 6. Not root, no ROOT.
o=$(PATH="$t/bin:$PATH" env -u ROOT sh "$S" mgr 2>&1); rc=$?
[ $rc -eq 1 ] && grep -q 'Run as root' <<<"$o" && ok "Run as root" \
  || bad "no ROOT: rc $rc $o"
nosudo noroot
[ $fail -eq 0 ] && echo "PASS" || echo "FAILED"
exit $fail
