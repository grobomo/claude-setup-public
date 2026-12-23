#!/bin/bash
# Test (#2259): briefing units verify, next run is 10:00 Chicago, installer is idempotent in a temp HOME.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
t() { local n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }
U=modules/briefing/units
t oncalendar grep -q '^OnCalendar=\*-\*-\* 10:00:00 America/Chicago$' $U/post-daily-briefing.timer
t persistent grep -q '^Persistent=true$' $U/post-daily-briefing.timer
t execstart grep -q '^ExecStart=%h/claude-setup/tools/post-daily-briefing$' $U/post-daily-briefing.service
if command -v systemd-analyze >/dev/null; then
  # verify needs the ExecStart target to exist: copy the units and make a stub
  mkdir -p "$T/v/claude-setup/tools"
  printf '#!/bin/sh\n' >"$T/v/claude-setup/tools/post-daily-briefing"; chmod +x "$T/v/claude-setup/tools/post-daily-briefing"
  sed "s#%h#$T/v#g" $U/post-daily-briefing.service >"$T/v/post-daily-briefing.service"
  cp $U/post-daily-briefing.timer "$T/v/"
  out=$(systemd-analyze verify "$T/v/post-daily-briefing.service" "$T/v/post-daily-briefing.timer" 2>&1)
  # only findings about our own units count; host noise (a sandboxed runner, newer systemd) does not
  bad_lines=$(grep -E 'post-daily-briefing\.(service|timer)' <<<"$out" | grep -v '^Failed to ' || true)
  t verify test -z "$bad_lines"
  cal=$(systemd-analyze calendar '*-*-* 10:00:00 America/Chicago' 2>&1)
  # 10:00 local to the zone: the next run reads 10:00:00 and its UTC time is not 10:00
  # shellcheck disable=SC2317
  cal_ok() { grep -Eq 'Next elapse.*10:00:00' <<<"$cal" && ! grep -Eq '\(in UTC\).* 10:00:00' <<<"$cal"; }
  t calendar cal_ok
  # "out:" lines survive the run-local-tests filter, so a CI failure shows why
  while IFS= read -r l; do [ -z "$l" ] || echo "out: $l"; done <<<"$out
$cal"
else
  echo "skip: no systemd-analyze"
fi
# installer twice with a stub systemctl
mkdir -p "$T/bin" "$T/home"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "$@" >>"$HOME/systemctl.log"' >"$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
for i in 1 2; do
  HOME="$T/home" PATH="$T/bin:$PATH" bash modules/briefing/install-briefing-timer.sh || bad "run $i exit"
  (cd "$T/home/.config/systemd/user" && sha256sum ./*) >"$T/sum$i"
done
t same-files cmp -s "$T/sum1" "$T/sum2"
t two-units test "$(wc -l <"$T/sum1")" = 2
t copied cmp -s $U/post-daily-briefing.timer "$T/home/.config/systemd/user/post-daily-briefing.timer"
t enable-twice test "$(grep -c 'enable --now post-daily-briefing.timer' "$T/home/systemctl.log")" = 2
t reload grep -q -- '--user daemon-reload' "$T/home/systemctl.log"
exit $fail
