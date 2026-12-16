#!/bin/sh
# Tests for checks/check-timers-overdue.sh (#520): fake systemctl with
# JSON fixtures, fake modules dir. No systemd needed.
# Usage: sh modules/monitoring/health-checks/tests/test_check_timers_overdue.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-timers-overdue.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir "$T/mods"
printf '[Timer]\nOnUnitActiveSec=5min\n' > "$T/mods/fast.timer"
printf '[Timer]\nOnCalendar=daily\n' > "$T/mods/day.timer"
printf '[Timer]\nOnCalendar=*:0/15\n' > "$T/mods/q.timer"
printf '[Timer]\nOnCalendar=Mon *-*-1..7 03:00\n' > "$T/mods/odd.timer"
printf '[Timer]\nOnUnitActiveSec=5min\n' > "$T/mods/idle.timer"
printf '[Timer]\nOnCalendar=Mon *-*-* 08:00:00 America/Chicago\n' > "$T/mods/wk.timer"
printf '[Timer]\nOnCalendar=Mon,Thu *-*-* 08:00:00\n' > "$T/mods/two.timer"
printf '[Timer]\nOnCalendar=Mon..Fri 08:00\n' > "$T/mods/range.timer"
printf '[Timer]\nOnCalendar=Sat..Mon 08:00\n' > "$T/mods/wrap.timer"
cat > "$T/systemctl" <<SH
#!/bin/sh
[ "\$1 \$2 \$3" = "--user list-timers --all" ] || exit 2
cat "$T/list.json"
SH
chmod +x "$T/systemctl"
export SYSTEMCTL=$T/systemctl TIMERS_MODULES=$T/mods TIMERS_NOW=${NOW:-1000000}
fails=0
# j UNIT AGE_S: one JSON entry, last trigger AGE_S ago (usec)
j() { printf '{"unit":"%s","last":%s,"next":1}' "$1" $(( (${NOW:-1000000} - $2) * 1000000 )); }
t() { # name want_rc want_text
    set +e; out=$("$S" 2>&1); rc=$?; set -e
    if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"; then echo "ok   $1"
    else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
echo "[$(j fast.timer 400),$(j day.timer 80000),$(j q.timer 1000)]" > "$T/list.json"
t "1 on time -> ok" 0 "3 timers on time"
echo "[$(j fast.timer 400),$(j q.timer 2700)]" > "$T/list.json"
t "2 3x late -> fail naming it" 1 "q.timer last ran 2700s"
echo "[$(j fast.timer 400),$(j q.timer 2700)]" > "$T/list.json"
t "2b only the late one is named" 1 "^timers overdue: q.timer[^;]*\$"
echo "[$(j fast.timer 590),$(j q.timer 1700)]" > "$T/list.json"
t "3 just under 2x -> ok" 0 "2 timers on time"
echo "[$(j fast.timer 400),{\"unit\":\"idle.timer\",\"last\":null,\"next\":1}]" > "$T/list.json"
t "4 never-run -> skipped, not fail" 0 "skipped: idle.timer never ran"
echo "[$(j odd.timer 99999),$(j other.timer 99999),$(j fast.timer 400)]" > "$T/list.json"
t "5 unjudgeable -> skipped and said so" 0 "odd.timer period unknown"
echo "[$(j other.timer 99999)]" > "$T/list.json"
t "6 timer not from modules/ -> ignored" 0 "0 timers on time"
echo "[]" > "$T/list.json"
t "7 disabled (not listed) -> ok" 0 "0 timers on time"
echo "not json" > "$T/list.json"
t "8 unreadable systemctl output -> fail" 1 "cannot read"
# 9-11: weekday rule (#748). Limit = 2x period.
# NOW is bigger so weekly ages stay positive.
NOW=3000000; TIMERS_NOW=$NOW; export NOW TIMERS_NOW
echo "[$(j wk.timer 1200000)]" > "$T/list.json"
t "9 weekly 13.9d ago -> ok" 0 "1 timers on time"
echo "[$(j wk.timer 1300000)]" > "$T/list.json"
t "9b weekly 15d ago -> overdue" 1 "wk.timer last ran 1300000s ago (limit 1209600s)"
# Largest circular gap x 86400, limit 2x (Mon..Fri 3d -> 6d, Mon,Thu 4d -> 8d)
echo "[$(j range.timer 198720)]" > "$T/list.json"
t "10 Mon..Fri 2.3d ago (weekend) -> ok" 0 "1 timers on time"
echo "[$(j range.timer 527040)]" > "$T/list.json"
t "10b Mon..Fri 6.1d ago -> overdue" 1 "range.timer last ran 527040s ago (limit 518400s)"
echo "[$(j two.timer 604800)]" > "$T/list.json"
t "10c Mon,Thu 7d ago -> ok" 0 "1 timers on time"
echo "[$(j two.timer 699840)]" > "$T/list.json"
t "10d Mon,Thu 8.1d ago -> overdue" 1 "two.timer last ran 699840s ago (limit 691200s)"
echo "[$(j wrap.timer 400000)]" > "$T/list.json"
t "10e Sat..Mon wraps: gap 5d, 4.6d ago -> ok" 0 "1 timers on time"
echo "[$(j odd.timer 99999)]" > "$T/list.json"
t "11 weekday + odd date -> still unknown" 0 "odd.timer period unknown"
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
