#!/bin/bash
# Tests for #2148: modules/cutover/retire-old-system.sh on fakes (no root,
# no systemd, no real settings). Fake systemctl keeps unit state in files.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# a copy of the tree the script needs: the real cutover tool, a fake measure
F=$T/root; mkdir -p "$F/modules/cutover" "$F/modules/hub" "$F/tools" "$T/units" "$T/st" "$T/home/.claude"
cp "$ROOT/modules/cutover/retire-old-system.sh" "$F/modules/cutover/"
cp "$ROOT/modules/cutover/cutover.py" "$F/modules/cutover/"
cp "$ROOT/modules/hub/client_env.py" "$F/modules/hub/"
cp "$ROOT/tools/cutover" "$F/tools/"
printf '#!/bin/bash\n[ -f %s/clean ]\n' "$T" >"$F/tools/phase5-measure"
printf 'wake.timer\nroute.timer\ngone.timer\nold.timer\n' >"$T/timers"
cat >"$T/sysctl" <<FAKE
#!/bin/bash
u=$T/units
case \$1 in
  list-unit-files) case \$2 in --*) exit 0 ;; esac; [ -f "\$u/\$2" ] && echo "\$2 enabled" ;;
  is-enabled) cat "\$u/\$2" ;;
  disable) echo disabled >"\$u/\$3"; echo "disable \$3" >>$T/calls ;;
  enable) echo enabled >"\$u/\$3"; echo "enable \$3" >>$T/calls ;;
esac
FAKE
chmod +x "$F/tools/phase5-measure" "$T/sysctl" "$F/modules/cutover/retire-old-system.sh"
reset() {
  rm -f "$T/home/.claude/settings.json" "$T"/calls "$T"/st/retire-old-system.disabled "$T"/home/.claude/settings.json.bak-retire
  echo enabled >"$T/units/wake.timer"; echo enabled >"$T/units/route.timer"
  echo disabled >"$T/units/old.timer"; rm -f "$T/units/gone.timer"
  cat >"$T/home/.claude/settings.json" <<'J'
{"hooks": {"Stop": [{"hooks": [{"command": "python3 keep-working-on-stop.py"}]}, {"hooks": [{"command": "other"}]}]}}
J
  touch "$T/clean"; CUTOVER_STATE=$T/st "$ROOT/tools/cutover" board new >/dev/null
}
export RETIRE_NO_ROOT_CHECK=1 RETIRE_STATE=$T/st RETIRE_SYSCTL=$T/sysctl RETIRE_TIMERS=$T/timers
export RETIRE_SETTINGS=$T/home/.claude/settings.json
R() { "$F/modules/cutover/retire-old-system.sh" "$@" 2>&1; }
U=$(id -un)
state_of() { cat "$T/units/$1"; }

reset; out=$(R --dry-run "$U"); rc=$?
check "dry-run: rc 0, would-lines, nothing changed" '[ $rc = 0 ] && echo "$out" | grep -q "wake.timer would disable" && [ "$(state_of wake.timer)" = enabled ] && [ ! -f "$T/calls" ] && grep -q keep-working "$RETIRE_SETTINGS"'
reset; out=$(R "$U"); rc=$?
check "run: rc 0, one line per unit" '[ $rc = 0 ] && echo "$out" | grep -q "^wake.timer disabled" && echo "$out" | grep -q "^route.timer disabled" && echo "$out" | grep -q "^gone.timer absent" && echo "$out" | grep -q "^old.timer already disabled"'
check "run: units disabled, hook gone, other hook kept, backup made" '[ "$(state_of wake.timer)" = disabled ] && ! grep -q keep-working "$RETIRE_SETTINGS" && grep -q other "$RETIRE_SETTINGS" && grep -q keep-working "$RETIRE_SETTINGS.bak-retire"'
out=$(R "$U"); rc=$?
check "second run: idempotent, no new calls" '[ $rc = 0 ] && [ "$(wc -l <"$T/calls")" = 2 ] && echo "$out" | grep -q "^wake.timer already disabled" && echo "$out" | grep -q "hook already removed"'
out=$(R --undo "$U"); rc=$?
check "undo: re-enables what it disabled, not old.timer" '[ $rc = 0 ] && [ "$(state_of wake.timer)" = enabled ] && [ "$(state_of route.timer)" = enabled ] && [ "$(state_of old.timer)" = disabled ] && echo "$out" | grep -q "^old.timer left as found"'
check "undo: settings restored" 'grep -q keep-working "$RETIRE_SETTINGS"'

reset; "$ROOT/tools/cutover" board shadow >/dev/null 2>&1; CUTOVER_STATE=$T/st "$ROOT/tools/cutover" board shadow >/dev/null
out=$(R "$U"); rc=$?
check "refuses when board is shadow" '[ $rc = 1 ] && echo "$out" | grep -q "^refused: board switch reads .shadow." && [ ! -f "$T/calls" ] && grep -q keep-working "$RETIRE_SETTINGS"'
rm -f "$T/st/cutover/board"; out=$(R "$U"); rc=$?
check "refuses when board is unset (reads old)" '[ $rc = 1 ] && echo "$out" | grep -q "reads .old."'
reset; rm "$T/clean"; out=$(R "$U"); rc=$?
check "refuses without 3 clean days" '[ $rc = 1 ] && echo "$out" | grep -q "builds gate failed" && [ ! -f "$T/calls" ]'
out=$(R --dry-run "$U"); rc=$?
check "dry-run is gated too" '[ $rc = 1 ]'
out=$(R --undo "$U"); rc=$?
check "undo needs no gate" '[ $rc = 0 ]'
out=$(R --bogus "$U"); rc=$?
check "bad flag: usage, rc 2" '[ $rc = 2 ]'
out=$(R 'a;b'); rc=$?
check "bad user: usage, rc 2" '[ $rc = 2 ]'
out=$(RETIRE_NO_ROOT_CHECK=0 R "$U"); rc=$?
[ "$(id -u)" = 0 ] || check "non-root refused" '[ $rc = 1 ] && echo "$out" | grep -q "run as root"'

# as root: every RETIRE_* name is refused (faked root; names only in output)
reset
out=$(RETIRE_FAKE_ROOT=1 R "$U"); rc=$?
check "root: RETIRE_* variables refused, no change" '[ $rc = 1 ] && echo "$out" | grep -q "refused: test variables" && echo "$out" | grep -q RETIRE_SYSCTL && [ ! -f "$T/calls" ] && grep -q keep-working "$RETIRE_SETTINGS"'
out=$(env -i PATH="$PATH" RETIRE_FAKE_ROOT=1 "$F/modules/cutover/retire-old-system.sh" "$U" 2>&1); rc=$?
check "root: a lone RETIRE_FAKE_ROOT is refused too" '[ $rc = 1 ] && echo "$out" | grep -q "refused: test variables"'
# symlinks at settings, backup, ledger are refused
reset; mv "$RETIRE_SETTINGS" "$T/real.json"; ln -s "$T/real.json" "$RETIRE_SETTINGS"
out=$(R "$U"); rc=$?
check "symlink at settings refused" '[ $rc = 1 ] && echo "$out" | grep -q "is a symlink" && [ ! -f "$T/calls" ]'
reset; ln -s "$T/target" "$RETIRE_SETTINGS.bak-retire"
out=$(R "$U"); rc=$?
check "dangling symlink at backup refused, target not created" '[ $rc = 1 ] && echo "$out" | grep -q "is a symlink" && [ ! -e "$T/target" ]'
out=$(R --undo "$U"); rc=$?
check "symlink at backup refused on undo too" '[ $rc = 1 ] && [ ! -e "$T/target" ]'
reset; ln -s "$T/target" "$T/st/retire-old-system.disabled"
out=$(R "$U"); rc=$?
check "symlink at ledger refused" '[ $rc = 1 ] && [ ! -e "$T/target" ] && [ ! -f "$T/calls" ]'
reset
out=$(R "$U"); rc=$?
check "settings written by temp file and move: no temp left, mode kept" '[ $rc = 0 ] && [ "$(ls "$T"/home/.claude | wc -l)" = 2 ]'

# systemd user manager unreachable: refuse in every mode, nothing changed
printf '#!/bin/bash\necho "Failed to connect to user scope bus" >&2\nexit 1\n' >"$T/sysctl-down"
chmod +x "$T/sysctl-down"
for m in "" --dry-run --undo; do
  reset
  # shellcheck disable=SC2086
  out=$(RETIRE_SYSCTL=$T/sysctl-down R $m "$U"); rc=$?
  check "manager unreachable ($m run): refused, nothing changed" '[ $rc = 1 ] && echo "$out" | grep -q "^refused: cannot reach .*systemd user manager" && ! echo "$out" | grep -q absent && [ ! -f "$T/st/retire-old-system.disabled" ] && [ ! -f "$T/calls" ] && grep -q keep-working "$RETIRE_SETTINGS" && [ ! -e "$RETIRE_SETTINGS.bak-retire" ]'
done

# every fold/retire timer still in the tree is pinned. The list also keeps
# units folded into clock jobs whose .timer file left the tree (#2545,
# #2599): installed copies on hosts still need disabling (#2649).
inv=$("$ROOT/tools/inventory-timers" --plan | sed 's/.*now //' | sort)
miss=$(comm -23 <(printf '%s\n' "$inv") <(sort "$ROOT/modules/cutover/retire-timers.txt"))
check "inventory-timers --plan is in retire-timers.txt" '[ -n "$inv" ] && [ -z "$miss" ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
