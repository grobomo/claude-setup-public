#!/bin/sh
# Tests enable-kernel-psi.sh with a FAKE grubby and a fake /proc dir.
# shellcheck disable=SC2015,SC2086
# Safe anywhere: changes nothing on the machine.
S=$(cd "$(dirname "$0")/.." && pwd)/enable-kernel-psi.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export PSI_DIR="$T/proc" GRUBBY="$T/grubby" PSI_TEST_NOROOT=1
# Fake grubby: --info prints $T/args; --update/--remove edit it and
# log the call to $T/calls.
cat > "$GRUBBY" <<'EOS'
#!/bin/sh
T=$(dirname "$0")
case $1 in
--info=DEFAULT) printf 'index=0\nargs="%s"\n' "$(cat "$T/args")" ;;
--update-kernel=ALL)
  echo "$*" >> "$T/calls"
  case $2 in --args=psi=1) printf '%s psi=1' "$(cat "$T/args")" > "$T/args";; esac
  case $2 in --remove-args=psi=1)
    sed 's/ *psi=1//' "$T/args" > "$T/a2"; mv "$T/a2" "$T/args";; esac ;;
esac
EOS
chmod +x "$GRUBBY"
fails=0
reset() { rm -rf "$T/proc" "$T/calls"; : > "$T/calls"
  echo "ro quiet" > "$T/args"; }
t() { # name want_text cmd...
  n=$1; w=$2; shift 2
  out=$(sh "$S" "$@" 2>&1); rc=$?
  if printf %s "$out" | grep -q -- "$w"; then echo "ok   $n"
  else echo "FAIL $n (rc=$rc): $out"; fails=$((fails+1)); fi
}
calls() { # name want_count
  c=$(wc -l < "$T/calls")
  if [ "$c" = "$2" ]; then echo "ok   $1"
  else echo "FAIL $1: $c grubby edits, want $2"; fails=$((fails+1)); fi
}
reset; t "status off" '^off$' status
t "enable adds" "reboot needed" enable; calls "enable edits once" 1
t "status after enable" '^set-needs-reboot$' status
t "enable again is a no-op" "reboot needed" enable
calls "idempotent: still one edit" 1
mkdir -p "$T/proc"; touch "$T/proc/memory"
t "status on" '^on$' status
t "enable when on" "already on" enable; calls "on: no new edit" 1
reset; t "dry-run shows command" "+ .*--args=psi=1" enable --dry-run
calls "dry-run changes nothing" 0
t "dry-run leaves status off" '^off$' status
reset; sh "$S" enable >/dev/null
t "disable removes" "psi=1 removed" disable
t "status off after rollback" '^off$' status
t "disable again is a no-op" "nothing to do" disable
t "bad command" "usage" frobnicate
t "bad option" "unknown option" enable --yes
# Root check: without the test hook a normal user is refused.
if [ "$(id -u)" != 0 ]; then
  out=$(PSI_TEST_NOROOT='' sh "$S" enable 2>&1) && r=0 || r=1
  if [ $r = 1 ] && echo "$out" | grep -q "needs root"
  then echo "ok   non-root refused"
  else echo "FAIL non-root refused: $out"; fails=$((fails+1)); fi
fi
# Unreadable boot config (grubby fails): never report "off".
printf '#!/bin/sh\nexit 1\n' > "$T/bad"; chmod +x "$T/bad"
reset
out=$(GRUBBY="$T/bad" sh "$S" status 2>&1); echo "$out" | grep -q unknown \
  && echo "ok   unreadable grubby: unknown" \
  || { echo "FAIL unreadable grubby: $out"; fails=$((fails+1)); }
out=$(GRUBBY="$T/bad" sh "$S" enable 2>&1) && r=0 || r=1
[ $r = 1 ] && echo "ok   unreadable grubby: enable refused" \
  || { echo "FAIL enable on unreadable grubby: $out"; fails=$((fails+1)); }
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails FAILED"; exit 1; }
