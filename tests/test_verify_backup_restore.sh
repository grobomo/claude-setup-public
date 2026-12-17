#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok() always returns 0
# Tests for modules/backup/restic/verify-backup-restore.sh (#1092).
# Part A: stub restic + stub podman (the "container" runs as a local bash).
# Part B: real podman with the cached image, stub restic.
# Part C: real restic + real podman, end to end.
# B and C skip loudly when podman, the image or restic is missing.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/backup/restic/verify-backup-restore.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
IMG=public.ecr.aws/docker/library/debian:12
# Rootless podman finds its image store via HOME; the tests fake HOME, so
# point podman at the real store first.
export XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
export XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}

mkhome() {
  H=$1; rm -rf "$H"; mkdir -p "$H/.config/claude-setup" "$H/.claude/projects/p"
  echo pw > "$H/pw"; chmod 600 "$H/pw"
  printf 'RESTIC_REPOSITORY=%s/repo\nRESTIC_PASSWORD_FILE=%s/pw\nBACKUP_INVENTORY=no\nBACKUP_PROJECTS=no\n' "$H" "$H" > "$H/.config/claude-setup/backup.conf"
  echo rules > "$H/.claude/CLAUDE.md"
  echo '{}' > "$H/.claude/settings.json"
  echo 'chat line' > "$H/.claude/projects/p/chat one.jsonl"
}

# Stub restic: "dump" prints the tar file $STUB_TAR (a snapshot made
# earlier by snap(), so later live edits are not in it).
mkdir -p "$T/bin"
cat > "$T/bin/restic" <<'EOS'
#!/bin/sh
echo "$@" > "$STUB_OUT/restic-args"
[ "${STUB_DUMP_RC:-0}" = 0 ] || exit "$STUB_DUMP_RC"
exec cat "$STUB_TAR"
EOS
# Stub podman: "image exists" -> $STUB_IMAGE_RC; "run" runs the last arg.
cat > "$T/bin/podman" <<'EOS'
#!/bin/bash
if [ "$1" = image ]; then exit "${STUB_IMAGE_RC:-0}"; fi
echo "$@" > "$STUB_OUT/podman-args"
for a; do last=$a; done
# Run in empty dirs: A17 checks nothing was unpacked into them.
cd "$STUB_OUT/cwd" && TMPDIR=$STUB_OUT/tmpd exec bash -c "$last"
EOS
chmod +x "$T/bin/restic" "$T/bin/podman"
mkdir -p "$T/cwd" "$T/tmpd"
export STUB_OUT=$T STUB_TAR=$T/snap.tar

snap() { tar -cf "$STUB_TAR" -C / "${1#/}/.claude"; }  # "backup" of home $1
tamper() { # change content, keep the mtime (not a normal edit)
  echo "$2" > "$T/x"; touch -r "$1" "$T/x"; cp -p "$T/x" "$1"
}
run() { o=$(HOME=$1 bash "$S" 2>&1); rc=$?; }

# ---- Part A: stubs
export RESTIC=$T/bin/restic PODMAN=$T/bin/podman
H=$T/h1; mkhome "$H"; snap "$H"
LOG=$H/.local/state/claude-setup/backup.log

run "$H"
[ $rc = 0 ] && ok "A1 clean restore passes" || no "A1 clean rc $rc: $o"
case $o in *"compared=3 mismatch=0"*) ok "A2 3 files compared" ;; *) no "A2 summary: $o" ;; esac
[ "$(cat "$T/restic-args")" = "dump --tag claude-state latest /" ] && ok "A3 restic dump args" || no "A3 args: $(cat "$T/restic-args")"
case $(cat "$T/podman-args") in "run --rm -i --network=none --pull=never --read-only --read-only-tmpfs=false $IMG bash -c "*) ok "A4 container: no network, no pull, read-only" ;; *) no "A4 podman args: $(cat "$T/podman-args")" ;; esac
grep -q 'restore-test exit=0 compared=3' "$LOG" && ok "A5 run logged" || no "A5 log"

# The point of the card: a changed file makes it fail and is named.
# Same mtime, so it is not a normal edit after the backup.
F="$H/.claude/projects/p/chat one.jsonl"
tamper "$F" tampered
run "$H"
[ $rc = 1 ] && ok "A6 changed file fails" || no "A6 rc $rc: $o"
case $o in *"MISMATCH $F"*) ok "A7 mismatch names the file" ;; *) no "A7 output: $o" ;; esac
grep -q 'restore-test exit=1 compared=3 mismatch=1' "$LOG" && ok "A8 failure logged" || no "A8 log"

# Normal edit after the backup (newer mtime) and a deleted file: counted.
mkhome "$H"; snap "$H"
echo 'new line' >> "$H/.claude/CLAUDE.md"; touch -d '+1 min' "$H/.claude/CLAUDE.md"
rm "$H/.claude/settings.json"
run "$H"
[ $rc = 0 ] && ok "A9 edited and deleted files do not fail" || no "A9 rc $rc: $o"
case $o in *"compared=1 mismatch=0 changed-since-backup=1 gone=1"*) ok "A10 counts edited and gone" ;; *) no "A10 summary: $o" ;; esac

mkhome "$H"; tar -cf "$T/empty.tar" -T /dev/null
STUB_TAR=$T/empty.tar run "$H"
[ $rc = 1 ] && case $o in *"no file could be compared"*) true ;; *) false ;; esac && ok "A11 empty restore fails" || no "A11 rc $rc: $o"
snap "$H"
STUB_DUMP_RC=3 run "$H"
[ $rc = 1 ] && case $o in *"restic dump failed (exit 3)"*) true ;; *) false ;; esac && ok "A12 dump failure fails" || no "A12 rc $rc: $o"
STUB_IMAGE_RC=1 run "$H"
[ $rc = 2 ] && case $o in *"is not pulled"*) true ;; *) false ;; esac && ok "A13 missing image -> 2" || no "A13 rc $rc: $o"
chmod 644 "$H/pw"; run "$H"; [ $rc = 2 ] && ok "A14 loose password file -> 2" || no "A14 rc $rc"
chmod 600 "$H/pw"
o=$(HOME=$H PODMAN=/nonexistent/podman bash "$S" 2>&1); rc=$?
[ $rc = 127 ] && ok "A15 missing podman -> 127" || no "A15 rc $rc"
o=$(HOME=$H bash "$S" extra 2>&1); rc=$?
[ $rc = 2 ] && ok "A16 argument refused -> 2" || no "A16 rc $rc"
# Manager review (#749 disk full): hash in the stream, unpack nothing.
left=$(find "$T/cwd" "$T/tmpd" -mindepth 1)
[ -z "$left" ] && ok "A17 nothing unpacked to disk" || no "A17 files left: $left"

# ---- Part B: real podman, cached image, stub restic
unset PODMAN
if ! command -v podman >/dev/null 2>&1 || ! podman image exists "$IMG" 2>/dev/null; then
  echo "skip B: real container test (podman or image $IMG missing)"
else
  mkhome "$H"; snap "$H"
  run "$H"
  [ $rc = 0 ] && case $o in *"compared=3 mismatch=0"*) true ;; *) false ;; esac && ok "B1 real container: clean passes" || no "B1 rc $rc: $o"
  F="$H/.claude/projects/p/chat one.jsonl"
  tamper "$F" tampered
  run "$H"
  [ $rc = 1 ] && case $o in *"MISMATCH $F"*) true ;; *) false ;; esac && ok "B2 real container: changed file fails" || no "B2 rc $rc: $o"
fi

# ---- Part C: real restic end to end
unset RESTIC
if ! command -v restic >/dev/null 2>&1 || ! command -v podman >/dev/null 2>&1 || ! podman image exists "$IMG" 2>/dev/null; then
  echo "skip C: real restic end-to-end test (restic, podman or image missing)"
else
  H=$T/h4; mkhome "$H"
  restic init --repo "$H/repo" --password-file "$H/pw" >/dev/null 2>&1
  HOME=$H bash "$D/modules/backup/restic/backup-claude-state.sh" >/dev/null 2>&1 || no "C0 backup failed"
  run "$H"
  [ $rc = 0 ] && ok "C1 real restore passes" || no "C1 rc $rc: $o"
  F=$H/.claude/CLAUDE.md
  tamper "$F" other
  run "$H"
  [ $rc = 1 ] && ok "C2 real restore: changed file fails" || no "C2 rc $rc: $o"
fi
exit $fail
