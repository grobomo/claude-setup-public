#!/bin/sh
# check-office.sh (#1890, folded from office-watchdog.timer, #476):
# runs check-office.py once (it logs, escalates and keeps its own
# streaks; WATCHDOG_ESCALATE=1 as the old unit set, decision 0107).
# Exit 1 only when the script itself fails (crash, bad python); the
# problems it finds are its own alerts, not a card from here.
# Env: OFFICE_SCRIPT (tests).
here=$(cd "$(dirname "$0")" && pwd)
s=${OFFICE_SCRIPT:-$here/../../../claude/office-watchdog/check-office.py}
WATCHDOG_ESCALATE=${WATCHDOG_ESCALATE:-1} python3 -I "$s" || { echo "check-office.py failed"; exit 1; }
