#!/bin/bash
# Tests #2268: installer into a temp HOME; units verify; sg wrap present.
# Usage: bash tests/phase5/test_install_phase5_units.sh
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if eval "$2"; then echo "ok $1"; else echo "FAIL $1"; fail=1; fi; }
export HOME=$T SKIP_SYSTEMCTL=1
bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
U=$T/.config/systemd/user
for u in board-follow; do
  ck "$u.service" "[ -f $U/$u.service ]"
  ck "$u.timer" "[ -f $U/$u.timer ]"
  ck "$u sg wrap" "grep -q '^ExecStart=/usr/bin/sg claude-hub -c ' $U/$u.service"
done
ck "no phase5 units (clock jobs, #2641)" "! ls $U/phase5-* >/dev/null 2>&1"
ck "no runner" "[ ! -e $U/runner.timer ] && [ ! -e $U/runner.service ]"
E=$T/.config/claude-vps/phase5-shadow.env
for k in HUB_SOCKET ROUTE_HEARTBEAT PLANNER_WOULD_FILE PLANNER_FILED_CMD; do
  ck "env $k" "grep -q '^$k=.' $E"
done
ck "env no placeholder" "! grep -q '%' $E"
ck "follower reads board.env" "grep -q 'board.env' $U/board-follow.service"
ck "no repo name in units" "! grep -rq 'OWNER/REPO\|github.com/' $U"
echo X=1 > "$E"; bash "$ROOT/modules/phase5/install-phase5-units.sh" >/dev/null
ck "env kept" "[ \"\$(cat $E)\" = X=1 ]"
if command -v systemd-analyze >/dev/null; then
  mkdir -p "$T/bin" "$T/xdg"; chmod 700 "$T/xdg"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/sg"; chmod +x "$T/bin/sg"
  for f in "$U"/*.service "$U"/*.timer; do
    if XDG_RUNTIME_DIR=$T/xdg systemd-analyze --user verify "$f" 2>&1 | grep -v 'sg\|board.env\|python3\|\.py\|\.target' | grep -q .; then
      echo "FAIL verify $(basename "$f")"; fail=1
    else echo "ok verify $(basename "$f")"; fi
  done
else echo "skip verify: no systemd-analyze"; fi
exit $fail
