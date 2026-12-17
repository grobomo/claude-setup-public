#!/usr/bin/env bash
# Tests for modules/backup/restic/maintain-backup-repo.sh (#1086).
# Part A: stub restic (runs anywhere). Part B: a real repository with many
# fake-dated snapshots; skips loudly if restic is missing.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/backup/restic/maintain-backup-repo.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }

mkhome() {
  H=$1; rm -rf "$H"; mkdir -p "$H/.config/claude-setup"
  echo pw > "$H/pw"; chmod 600 "$H/pw"
  printf 'RESTIC_REPOSITORY=%s/repo\nRESTIC_PASSWORD_FILE=%s/pw\n' "$H" "$H" > "$H/.config/claude-setup/backup.conf"
}

mkdir -p "$T/bin"
cat > "$T/bin/restic" <<'EOS'
#!/bin/sh
echo "$@" > "$STUB_OUT/args"
exit "${STUB_RC:-0}"
EOS
chmod +x "$T/bin/restic"; export STUB_OUT=$T; export RESTIC=$T/bin/restic

mkhome "$T/h1"; LOG=$T/h1/.local/state/claude-setup/backup.log
HOME=$T/h1 bash "$S" forget >/dev/null 2>&1; rc=$?
a=$(cat "$T/args")
[ $rc = 0 ] && ok "forget exits 0" || no "forget rc $rc"
case $a in "forget --tag claude-state --group-by host,tags --keep-hourly 24 --keep-daily 14 --keep-weekly 8 --keep-monthly 12 --prune") ok "forget args" ;; *) no "forget args: $a" ;; esac
HOME=$T/h1 bash "$S" forget --no-prune >/dev/null 2>&1
case $(cat "$T/args") in *--prune*) no "--no-prune still prunes" ;; *keep-monthly\ 12) ok "--no-prune drops --prune" ;; *) no "no-prune args" ;; esac
HOME=$T/h1 bash "$S" check >/dev/null 2>&1; rc=$?
[ "$(cat "$T/args")" = "check --read-data-subset=5%" ] && [ $rc = 0 ] && ok "check args" || no "check args: $(cat "$T/args")"
grep -q ' forget exit=0' "$LOG" && grep -q ' check exit=0' "$LOG" && ok "runs logged" || no "log"
STUB_RC=1 HOME=$T/h1 bash "$S" check >/dev/null 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'check exit=1' "$LOG" && ok "check failure passed through and logged" || no "failure rc $rc"
HOME=$T/h1 bash "$S" bogus >/dev/null 2>&1; [ $? = 2 ] && ok "bad mode -> 2" || no "bad mode"
HOME=$T/h1 bash "$S" >/dev/null 2>&1; [ $? = 2 ] && ok "no mode -> 2" || no "no mode"
chmod 644 "$T/h1/pw"; HOME=$T/h1 bash "$S" check >/dev/null 2>&1; [ $? = 2 ] && ok "loose password file refused" || no "loose pw"
HOME=$T/h1 RESTIC=/nonexistent/restic bash "$S" check >/dev/null 2>&1; rc=$?
[ $rc = 2 ] || [ $rc = 127 ] && ok "missing restic fails" || no "missing restic $rc"

# ---- Part B: real restic, many fake snapshots
unset RESTIC
if ! command -v restic >/dev/null 2>&1; then
  echo "skip real-restic retention test (restic is not installed)"
else
  mkhome "$T/h2"; R=$T/h2/repo; P="--repo $R --password-file $T/h2/pw"
  # shellcheck disable=SC2086
  restic init $P >/dev/null 2>&1
  mkdir "$T/data"; echo x > "$T/data/f"
  # 48 hourly snapshots in the last 2 days, then one a day at 12:00 for 100 days,
  # all dated relative to a fixed "now" so the result does not depend on the clock.
  now=$(date -u -d '2026-06-01 12:00:00' +%s)
  n=0
  mk() { # $1 = epoch
    # shellcheck disable=SC2086
    restic backup $P --tag claude-state --time "$(date -u -d "@$1" '+%Y-%m-%d %H:%M:%S')" "$T/data" >/dev/null 2>&1 && n=$((n+1))
  }
  for h in $(seq 0 47); do mk $((now - h*3600)); done
  for d in $(seq 3 100); do mk $((now - d*86400)); done
  # one snapshot with another tag: forget must not touch it
  # shellcheck disable=SC2086
  restic backup $P --tag other --time "2020-01-01 00:00:00" "$T/data" >/dev/null 2>&1
  HOME=$T/h2 bash "$S" forget >/dev/null 2>&1 && ok "real forget exits 0" || no "real forget"
  # shellcheck disable=SC2086
  kept=$(restic snapshots $P --tag claude-state --json 2>/dev/null | grep -o '"time":"[^"]*"' | sed 's/"time":"//;s/[.T].*//;s/"//' | wc -l)
  [ "$kept" -le 58 ] && [ "$kept" -ge 30 ] && ok "kept $kept of $n (at most 58)" || no "kept $kept of $n"
  # shellcheck disable=SC2086
  restic snapshots $P --tag other --json 2>/dev/null | grep -q 2020-01-01 && ok "other-tag snapshot untouched" || no "other tag removed"
  # shellcheck disable=SC2086
  restic snapshots $P --tag claude-state --json 2>/dev/null | grep -q '2026-06-01T12:00' && ok "newest kept" || no "newest dropped"
  # shellcheck disable=SC2086
  restic snapshots $P --tag claude-state --json 2>/dev/null | grep -q '2026-05-31T13:00' && ok "24th newest hour kept" || no "hourly dropped"
  # shellcheck disable=SC2086
  restic snapshots $P --tag claude-state --json 2>/dev/null | grep -q '2026-05-30T20:00' && no "surplus hourly kept" || ok "surplus hourly pruned"
  HOME=$T/h2 bash "$S" check >/dev/null 2>&1 && ok "real check exits 0" || no "real check"
fi
exit $fail
