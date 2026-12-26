#!/bin/sh
# Tests check-login-root-jobs.sh (#1880, #2927) with a fake systemctl:
# ok when the timer is active and the OnFailure unit has a User=,
# fails when the timer is not active or User= is empty.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/sc" <<'S'
#!/bin/sh
case $1 in
is-active) echo "$FAKE"; [ "$FAKE" = active ]; exit ;;
show) echo "$FAKEUSER"; exit 0 ;;
esac
echo "$*"
S
chmod +x "$T/sc"
fail=0
run() { SYSTEMCTL=$T/sc sh "$D/check-login-root-jobs.sh" >/dev/null; }
FAKEUSER=svc FAKE=active run \
  && echo "ok   active timer passes" || { echo "FAIL active"; fail=1; }
FAKEUSER=svc FAKE=inactive run \
  && { echo "FAIL inactive passed"; fail=1; } || echo "ok   inactive timer fails"
FAKEUSER='' FAKE=active run \
  && { echo "FAIL empty User passed"; fail=1; } || echo "ok   empty User fails"
FAKEUSER=svc FAKE=active run \
  && echo "ok   User set passes" || { echo "FAIL User set"; fail=1; }
exit $fail
