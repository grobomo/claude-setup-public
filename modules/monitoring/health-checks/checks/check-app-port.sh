#!/bin/sh
# check-app-port.sh [ENV_FILE]: the todo app answers HTTP (#530).
# Host and port come from the app's own env file (BIND, PORT; the
# same defaults as serve-comms-app.py), never hardcoded here. Any
# HTTP status counts as an answer (a login page is fine); no answer
# in 5 s fails. The env file is read with grep, never sourced.
# Exit 0 = ok. First output line = the reason.
F=${1:-$HOME/.config/claude-setup/comms-app.env}
val() {
    [ -r "$F" ] || { echo "$2"; return; }
    v=$(grep "^$1=" "$F" | tail -n 1 | cut -d= -f2- | tr -d "\"'")
    echo "${v:-$2}"
}
H=$(val BIND 10.20.30.1)
P=$(val PORT 8080)
case "$H$P" in *[!A-Za-z0-9.:-]*) echo "bad BIND/PORT in $F"; exit 1;; esac
case "$P" in *[!0-9]*) echo "bad PORT in $F"; exit 1;; esac
C=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://$H:$P/" 2>/dev/null)
if [ -n "$C" ] && [ "$C" != 000 ]; then
    echo "app answers on port $P (HTTP $C)"
    exit 0
fi
echo "app does not answer on port $P within 5 s"
exit 1
