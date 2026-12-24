#!/bin/sh
# Tests for checks/check-unit-drift.sh (#529): fixture dirs, HOME
# override. Usage: sh modules/monitoring/health-checks/tests/test_check_unit_drift.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-unit-drift.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/mods/a" "$T/mods/b" "$T/home"
export DRIFT_MODULES="$T/mods" HOME="$T/home"
U=$T/home/.config/systemd/user
fails=0
reset() {
  rm -rf "$T/home/.config"; mkdir -p "$U"
  printf '[Service]\nExecStart=/bin/true\n' > "$T/mods/a/x.service"
  printf '[Timer]\nOnCalendar=hourly\n' > "$T/mods/b/x.timer"
  cp "$T/mods/a/x.service" "$T/mods/b/x.timer" "$U/"
}
t() { # name want_rc want_text
  set +e; out=$("$S" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
reset
t "1 identical -> ok" 0 "2 installed module units match"
echo "# edit" >> "$U/x.service"
t "2 changed unit -> names it" 1 "^x.service differs\$"
reset; rm "$U/x.timer"
t "3 not installed is not drift" 0 "1 installed"
reset; mkdir "$U/x.timer.d"; echo "[Timer]" > "$U/x.timer.d/o.conf"
t "4 drop-in -> names unit and file" 1 "^x.timer drop-in: o.conf\$"
reset; mkdir "$U/other.service.d"; echo x > "$U/other.service.d/o.conf"
t "5 drop-in of non-module unit ignored" 0 "match"
reset; echo "# e" >> "$U/x.service"; mkdir "$U/x.timer.d"; echo x > "$U/x.timer.d/o.conf"
t "6 two problems, two lines" 1 "differs"
[ "$(printf %s "$out" | wc -l)" = 1 ] && echo "ok   6b two lines" || { echo "FAIL 6b: $out"; fails=$((fails+1)); }
reset
printf '[Service]\nExecStart=%%h/claude-setup/x\n' > "$T/mods/a/x.service"
printf '[Service]\nExecStart=%s/x\n' "$T" > "$U/x.service"
t "7 installer path rewrite -> no drift" 0 "match"
printf '[Service]\nExecStart=%s/y\n' "$T" > "$U/x.service"
t "8 rewrite plus real change -> drift" 1 "^x.service differs\$"
# --- heredoc-generated units (#897): real installers, temp HOME
S2=$D/../../claude/gsu-run
# gh in ~/.local/bin, as on the server; units installed with the
# health service PATH (#902).
B=$T/home/.local/bin
mkdir -p "$T/inst" "$T/inst.orig" "$B" "$T/shim"
cp "$S2/install-watch-gsu-runs.sh" "$S2/install-sudo-audit-github-record.sh" "$S2/unit-installers.list" "$T/inst/"
cp "$T/inst/"*.sh "$T/inst.orig/"
printf '#!/bin/sh\n' > "$B/gh"; chmod +x "$B/gh"
cp "$B/gh" "$T/shim/gh"
export DRIFT_INSTALLERS="$T/inst"
IP=$B:/usr/local/bin:/usr/bin:/bin
fresh() {
  reset; rm -f "$U"/x.*
  PATH=$IP UNIT_DIR=$U NO_SYSTEMCTL=1 sh "$T/inst/install-watch-gsu-runs.sh" >/dev/null
  PATH=$IP UNIT_DIR=$U NO_SYSTEMCTL=1 sh "$T/inst/install-sudo-audit-github-record.sh" >/dev/null
}
fresh
t "9 fresh install -> ok" 0 "4 installed"
sed 's/Check gsu run logs every minute/Check gsu run logs often/' "$T/inst.orig/install-watch-gsu-runs.sh" > "$T/inst/install-watch-gsu-runs.sh"
t "10 installer text changed -> alert" 1 "^claude-watch-gsu-runs.timer differs from install-watch-gsu-runs.sh\$"
cp "$T/inst.orig/install-watch-gsu-runs.sh" "$T/inst/"
echo "# comment" >> "$T/inst/install-watch-gsu-runs.sh"
t "11 unrelated installer change -> nothing" 0 "4 installed"
cp "$T/inst.orig/install-watch-gsu-runs.sh" "$T/inst/"
echo "# edit" >> "$U/claude-sudo-audit-post.path"
t "12 installed copy edited -> alert" 1 "^claude-sudo-audit-post.path differs"
fresh; rm "$U"/claude-sudo-audit-post.*
t "13 not installed -> ok" 0 "2 installed"
fresh; OLD=$PATH; PATH=$T/shim:$PATH
t "14 gh shim first on caller PATH -> ok" 0 "4 installed"
PATH=$OLD
[ ! -e "$T/home/.local/state" ] && [ ! -e "$T/home/.config/claude-setup" ] \
  && echo "ok   15 renderer touched no state/config" || { echo "FAIL 15"; fails=$((fails+1)); }
# --- orphan units (#2496): fresh install = shipped + rendered units
printf 'ok.timer  # comment\n# z.timer\n' > "$T/allow"
export DRIFT_ALLOW="$T/allow"
fresh; printf '[Timer]\n' > "$U/z.timer"
t "16 orphan unit -> named, fails" 1 "^orphan unit: z.timer (no repo source)\$"
fresh; printf '[Timer]\n' > "$U/ok.timer"
t "17 allowed unit -> ok" 0 "no orphans"
fresh; ln -s /dev/null "$U/masked.service"; mkdir "$U/sub.target"
mkdir "$U/timers.target.wants"; ln -s ../x.timer "$U/timers.target.wants/x.timer"
t "18 symlink, subdir -> ok" 0 "no orphans"
fresh; printf '[Timer]\n' > "$U/z.timer"; printf '[Path]\n' > "$U/y.path"
t "19 two orphans, two lines" 1 "^orphan unit: y.path"
[ "$(printf %s "$out" | grep -c '^orphan unit:')" = 2 ] && echo "ok   19b both named" || { echo "FAIL 19b: $out"; fails=$((fails+1)); }
# --- retire list (#2534)
mkdir -p "$T/mods/cutover"; printf 'r.timer # old\n' > "$T/mods/cutover/retire-timers.txt"
fresh; printf '[Timer]\n' > "$U/r.timer"; printf '[Service]\n' > "$U/r.service"
t "20 retire-listed timer+service -> info, ok" 0 "^waits on Phase 6 retire (#2148): r\$"
[ "$(printf %s "$out" | grep -c 'waits on')" = 1 ] && echo "ok   20b one info line" || { echo "FAIL 20b: $out"; fails=$((fails+1)); }
fresh; printf '[Timer]\n' > "$U/r.timer"; printf '[Timer]\n' > "$U/z.timer"
t "21 unlisted orphan still fails" 1 "^orphan unit: z.timer"
rm -rf "$T/mods/cutover"
[ "$fails" = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
