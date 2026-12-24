#!/bin/bash
# Test (#2569): install-briefing-timer.sh now retires the old user timer; idempotent in a temp HOME.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { local n=$1; shift; if "$@"; then echo "ok: $n"; else echo "FAIL: $n"; fail=1; fi; }
mkdir -p "$T/bin" "$T/home/.config/systemd/user"
touch "$T/home/.config/systemd/user/post-daily-briefing.timer" "$T/home/.config/systemd/user/post-daily-briefing.service"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'echo "$@" >>"$HOME/systemctl.log"' >"$T/bin/systemctl"; chmod +x "$T/bin/systemctl"
for i in 1 2; do
  HOME="$T/home" PATH="$T/bin:$PATH" bash modules/briefing/install-briefing-timer.sh || { echo "FAIL: run $i exit"; fail=1; }
done
t timer-removed test ! -e "$T/home/.config/systemd/user/post-daily-briefing.timer"
t service-removed test ! -e "$T/home/.config/systemd/user/post-daily-briefing.service"
t disabled grep -q 'disable --now post-daily-briefing.timer' "$T/home/systemctl.log"
t no-enable bash -c '! grep -q "enable --now" "$1"' _ "$T/home/systemctl.log"
exit $fail
