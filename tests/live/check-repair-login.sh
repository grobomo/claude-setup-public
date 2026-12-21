#!/bin/bash
# check-repair-login.sh (#1793, plan rebuild-phase-2 step 5, section 16 check): the manager runs
# it ONCE after the gsu install of repair-run.service. It proves, on the live host, that
# `claude -p` from the root-owned unit finds its login, stays inside its memory limit, and that
# the installed files are root-owned and not writable by others. Nothing here is a worker job.
#   bash tests/live/check-repair-login.sh [UNIT]      default UNIT=repair-run.service
# Needs: the unit installed (systemctl cat works). Starts a throwaway transient copy, not the unit.
UNIT=${1:-repair-run.service}
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

for f in $(systemctl cat "$UNIT" 2>/dev/null | sed -n 's/^# \(\/.*\)$/\1/p') /opt/claude-setup/modules/watchdog/repair-run /opt/claude-setup/modules/watchdog/repair-allowlist.txt; do
    [ -e "$f" ] || continue
    [ "$(stat -c %U "$f")" = root ] || bad "$f is not owned by root"
    [ -z "$(find "$f" -perm /022)" ] || bad "$f is writable by group or others"
done
user=$(systemctl show -p User --value "$UNIT")
mem=$(systemctl show -p MemoryMax --value "$UNIT")
if [ -z "$user" ] || [ "$mem" = infinity ]; then bad "unit has no User= or MemoryMax= ($user, $mem)"; fi
echo "unit: User=$user MemoryMax=$mem"
# a no-op prompt as the account, inside the same memory cap, to see the login is found
out=$(systemd-run --quiet --wait --collect --pipe -p "User=$user" -p "MemoryMax=$mem" -p NoNewPrivileges=yes \
      -E CLAUDE_ROLE=repair -- timeout 120 claude -p "Reply with the single word ok" --output-format json 2>&1)
echo "$out" | head -c 600; echo
case $out in *'"is_error":false'*) echo "ok: login found" ;; *) bad "claude -p did not answer (login not found? see the plan fallback)" ;; esac
[ $fails = 0 ] && echo "ok: repair login check" || echo "FAIL: $fails"
exit $((fails > 0))
