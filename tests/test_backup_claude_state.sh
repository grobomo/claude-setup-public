#!/usr/bin/env bash
# Tests for modules/backup/restic/backup-claude-state.sh (#1079).
# Part A uses a stub restic (runs anywhere). Part B is the real round trip
# (backup, change, backup, restore, compare); it skips if restic is missing.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/backup/restic/backup-claude-state.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }

mkhome() { # $1 = home dir
  H=$1; rm -rf "$H"; mkdir -p "$H/.claude/projects/p" "$H/.config/claude-setup" "$H/.local/state/claude-setup" "$H/proj/.git" "$H/.ssh"
  echo rules > "$H/.claude/CLAUDE.md"; echo '{}' > "$H/.claude/settings.json"
  echo chat > "$H/.claude/projects/p/chat.jsonl"; echo '{}' > "$H/.claude.json"
  echo state > "$H/.local/state/claude-setup/s.txt"; echo work > "$H/proj/work.txt"
  echo SECRET > "$H/.claude/.credentials.json"; echo KEY > "$H/.ssh/id_ed25519"
  echo SECRET > "$H/proj/.credentials.json"
  echo pw > "$H/pw"; chmod 600 "$H/pw"
  printf 'RESTIC_REPOSITORY=%s/repo\nRESTIC_PASSWORD_FILE=%s/pw\nBACKUP_INVENTORY=no\n' "$H" "$H" > "$H/.config/claude-setup/backup.conf"
}

# ---- Part A: stub restic
mkdir -p "$T/bin"
cat > "$T/bin/restic" <<'EOS'
#!/bin/sh
echo "$@" > "$STUB_OUT/args"; echo "$RESTIC_REPOSITORY $RESTIC_PASSWORD_FILE" > "$STUB_OUT/env"
echo "Added to the repository: 1.5 KiB (1.0 KiB stored)"
exit "${STUB_RC:-0}"
EOS
chmod +x "$T/bin/restic"; export STUB_OUT=$T; export RESTIC=$T/bin/restic

mkhome "$T/h1"
out=$(HOME=$T/h1 bash "$S" 2>&1); rc=$?
[ $rc = 0 ] && ok "stub run exits 0" || no "stub run ($rc: $out)"
a=$(cat "$T/args")
for p in "$T/h1/.claude/CLAUDE.md" "$T/h1/.claude/projects" "$T/h1/.claude.json" "$T/h1/.local/state/claude-setup" "$T/h1/proj"; do
  case " $a " in *" $p "*) ok "path $p" ;; *) no "path $p missing: $a" ;; esac
done
case $a in *"--exclude $T/h1/.claude/.credentials.json"*"--exclude .credentials.json"*) ok "credentials excluded" ;; *) no "excludes: $a" ;; esac
[ "$(cat "$T/env")" = "$T/h1/repo $T/h1/pw" ] && ok "repo and password file from config" || no "env: $(cat "$T/env")"
grep -q 'exit=0 Added to the repository: 1.5 KiB' "$T/h1/.local/state/claude-setup/backup.log" && ok "log has Added size" || no "log"
grep -Eq 'RESTIC_REPOSITORY=[^$]' "$S" && no "script hardcodes a repository" || ok "no repository in script"

STUB_RC=3 HOME=$T/h1 bash "$S" >/dev/null 2>&1; rc=$?
[ $rc = 3 ] && ok "restic exit 3 passed through" || no "rc passthrough ($rc)"
grep -q 'exit=3' "$T/h1/.local/state/claude-setup/backup.log" && ok "failure logged" || no "failure not logged"

chmod 644 "$T/h1/pw"; out=$(HOME=$T/h1 bash "$S" 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q 'chmod 600' && ok "loose password file refused" || no "loose pw ($rc)"
chmod 600 "$T/h1/pw"
rm "$T/h1/.config/claude-setup/backup.conf"; out=$(HOME=$T/h1 bash "$S" 2>&1); rc=$?
[ $rc = 2 ] && ok "missing config -> 2" || no "missing config ($rc)"
mkhome "$T/h1"; echo 'EVIL=$(touch /tmp/x)' >> "$T/h1/.config/claude-setup/backup.conf"
out=$(HOME=$T/h1 bash "$S" 2>&1); rc=$?
[ $rc = 2 ] && ok "unknown config key refused" || no "unknown key ($rc)"
out=$(HOME=$T/h1 RESTIC=/nonexistent/restic bash "$S" 2>&1); rc=$?
[ $rc = 2 ] || [ $rc = 127 ] && ok "missing restic fails" || no "missing restic ($rc)"

# ---- Part B: real restic
unset RESTIC
if ! command -v restic >/dev/null 2>&1; then
  echo "skip real-restic round trip (restic is not installed)"
else
  mkhome "$T/h2"; restic init --repo "$T/h2/repo" --password-file "$T/h2/pw" >/dev/null 2>&1
  HOME=$T/h2 bash "$S" >/dev/null 2>&1 && ok "real backup 1" || no "real backup 1"
  echo changed > "$T/h2/proj/work.txt"; echo more >> "$T/h2/.claude/projects/p/chat.jsonl"
  HOME=$T/h2 bash "$S" >/dev/null 2>&1 && ok "real backup 2" || no "real backup 2"
  [ "$(grep -c 'Added to the repository' "$T/h2/.local/state/claude-setup/backup.log")" = 2 ] && ok "two Added lines logged" || no "Added lines"
  restic restore latest --repo "$T/h2/repo" --password-file "$T/h2/pw" --target "$T/restore" >/dev/null 2>&1 || no "restore"
  R=$T/restore$T/h2; good=1
  for f in proj/work.txt .claude/projects/p/chat.jsonl .claude/CLAUDE.md .claude.json .local/state/claude-setup/s.txt; do
    [ "$(sha256sum < "$T/h2/$f")" = "$(sha256sum < "$R/$f" 2>/dev/null)" ] || { good=0; echo "  differs: $f"; }
  done
  [ $good = 1 ] && ok "restored checksums match live files (incl. changed ones)" || no "checksums"
  [ -z "$(find "$T/restore" -name .credentials.json -o -name id_ed25519)" ] && ok "no credential file in snapshot" || no "credential in snapshot"
fi
exit $fail
