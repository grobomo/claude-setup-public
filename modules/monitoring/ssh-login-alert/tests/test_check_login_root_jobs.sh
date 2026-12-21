#!/bin/sh
# Tests check-login-root-jobs.sh (#1880) with a fake systemctl:
# ok when the timer is active, fails when it is not.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\n[ "$1" = is-active ] && { echo "$FAKE"; [ "$FAKE" = active ]; exit; }\necho "$*"\n' > "$T/sc"
chmod +x "$T/sc"
fail=0
FAKE=active SYSTEMCTL=$T/sc sh "$D/check-login-root-jobs.sh" >/dev/null \
  && echo "ok   active timer passes" || { echo "FAIL active"; fail=1; }
FAKE=inactive SYSTEMCTL=$T/sc sh "$D/check-login-root-jobs.sh" >/dev/null \
  && { echo "FAIL inactive passed"; fail=1; } || echo "ok   inactive timer fails"
exit $fail
