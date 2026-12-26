#!/bin/bash
# shellcheck disable=SC2015 # ok/bad return 0: A && ok || bad is safe
# #3290: install-runner-units.sh renders the drafts with USER
# replaced, prints the sudo plan, never runs sudo, and refuses
# a draft without KillMode=process.
set -u
S=$(cd "$(dirname "$0")/../.." && pwd)/modules/runner/install-runner-units.sh
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
me=$(id -un)
mkdir -p "$t/d" "$t/bin"
# A fake sudo on PATH proves the script never calls it.
printf '#!/bin/sh\ntouch %s/sudo-ran\n' "$t" > "$t/bin/sudo"
chmod +x "$t/bin/sudo"
cat > "$t/d/runner.service.draft" <<'U'
[Service]
User=USER
Environment=HOME=/home/USER
WorkingDirectory=/home/USER
KillMode=process
ExecStart=/x /home/USER/a USERS
U
printf '[Timer]\nOnBootSec=1min\n' > "$t/d/runner.timer.draft"
o=$(PATH="$t/bin:$PATH" RUNNER_DRAFT_DIR="$t/d" \
  bash "$S" "$t/out" 2>&1); rc=$?
[ $rc -eq 0 ] && ok "exit 0" || bad "exit $rc: $o"
r=$t/out/runner.service
[ "$(grep -c "$me" "$r")" -eq 4 ] && ok "USER replaced in 4 lines" \
  || bad "USER not replaced: $(cat "$r")"
grep -qw USER "$r" && bad "USER left" || ok "no USER left"
grep -q 'USERS' "$r" && ok "USERS word kept" || bad "USERS changed"
[ -f "$t/out/runner.timer" ] && ok "timer rendered" || bad "no timer"
for l in "sudo cp $t/out/runner.service $t/out/runner.timer /etc/systemd/system/" \
  "sudo systemctl daemon-reload" \
  "sudo systemctl enable --now runner.timer" \
  "systemctl show runner.service -p KillMode"; do
  grep -qxF -- "$l" <<<"$o" || grep -qF -- "Check: $l" <<<"$o" \
    && ok "plan: $l" || bad "plan missing: $l"
done
[ -e "$t/sudo-ran" ] && bad "sudo ran" || ok "sudo never ran"
# Refuse: no KillMode=process.
sed -i '/KillMode/d' "$t/d/runner.service.draft"
o=$(RUNNER_DRAFT_DIR="$t/d" bash "$S" "$t/out2" 2>&1); rc=$?
[ $rc -eq 1 ] && grep -q 'lacks KillMode=process' <<<"$o" \
  && ok "refuses without KillMode" || bad "no refuse: rc $rc $o"
[ -e "$t/out2/runner.service" ] && bad "rendered anyway" \
  || ok "nothing rendered on refuse"
# Root safety: bad OUT_DIR -> exit 2, nothing rendered (#3290).
printf 'KillMode=process\n' >> "$t/d/runner.service.draft"
mkdir -p "$t/real" "$t/w777" "$t/sp ace"
: > "$t/file"
ln -s "$t/real" "$t/link"; chmod 777 "$t/w777"
# Each case names its own reason: a symlink is
# also "writable" to stat, so rc alone hides a
# dropped symlink check (#3293).
for c in "link:symlink" "w777:writable" \
  "sp ace:odd characters" "file:not a dir"; do
  d="$t/${c%%:*}"; why=${c#*:}
  o=$(RUNNER_DRAFT_DIR="$t/d" bash "$S" "$d" 2>&1); rc=$?
  [ $rc -eq 2 ] && ok "refuse $d" || bad "rc $rc for $d: $o"
  case $o in *"$why"*) ok "why: $why" ;;
    *) bad "want '$why' for $d: $o" ;; esac
  [ -e "$d/runner.service" ] && bad "rendered in $d" \
    || ok "nothing in $d"
done
# Owner case (#3300, #3294, part of #1728): /usr
# is root's, so a normal user sees "not owned".
# As root /usr IS owned and the installer would
# write units there, so root skips it.
if [ "$(id -u)" -ne 0 ] \
  && [ "$(stat -c %u /usr)" != "$(id -u)" ]; then
  o=$(RUNNER_DRAFT_DIR="$t/d" bash "$S" /usr 2>&1)
  rc=$?
  [ $rc -eq 2 ] && ok "refuse /usr" || bad "rc $rc for /usr: $o"
  case $o in *"not owned"*) ok "why: not owned" ;;
    *) bad "want 'not owned' for /usr: $o" ;; esac
  [ -e /usr/runner.service ] && bad "rendered in /usr" \
    || ok "nothing in /usr"
else
  echo "skip: owner case (running as root)"
fi
[ $fail -eq 0 ] && echo PASS || { echo FAILED; exit 1; }
