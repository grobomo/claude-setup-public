#!/bin/bash
# Tests for uninstall-console-runner.sh (#3531). No root needed.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/install-console-runner.sh
S=${UNINSTALL:-$D/uninstall-console-runner.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
inst() { CR_ROOT=$1 sh "$I" >/dev/null 2>&1; }
unin() { CR_ROOT=$1 sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }

mkdir "$T/a"; inst "$T/a"
mkdir -p "$T/a/dev/shm/cred-console-runner"; echo s > "$T/a/dev/shm/cred-console-runner/cred"
if unin "$T/a" && [ -z "$(find "$T/a" -type f)" ] &&
  [ ! -e "$T/a/var/lib/console-runner" ] && [ ! -e "$T/a/etc/console-runner" ] &&
  [ ! -e "$T/a/usr/local/lib/console-runner" ] && [ ! -e "$T/a/dev/shm/cred-console-runner" ]
then ok "uninstall removes every file and the four dirs"
else bad "uninstall removes every file and the four dirs"; fi

if unin "$T/a"; then ok "second uninstall exits 0"
else bad "second uninstall exits 0"; fi

mkdir "$T/b"; inst "$T/b"
mkdir -p "$T/b/dev/shm/cred-console-runner"; echo s > "$T/b/dev/shm/cred-console-runner/cred"
before=$(find "$T/b" | sort | sha256sum)
if unin "$T/b" --dry-run && [ "$before" = "$(find "$T/b" | sort | sha256sum)" ] &&
  grep -q "would remove $T/b/var/lib/console-runner\$" "$T/out" &&
  grep -q "would remove $T/b/etc/console-runner\$" "$T/out" &&
  grep -q "would remove $T/b/usr/local/lib/console-runner\$" "$T/out" &&
  grep -q "would remove $T/b/dev/shm/cred-console-runner\$" "$T/out" &&
  [ -f "$T/b/dev/shm/cred-console-runner/cred" ]
then ok "dry run removes nothing and names each path"
else bad "dry run removes nothing and names each path"; fi

mkdir -p "$T/c/var/lib/console-runner" "$T/c/usr" "$T/victim"
echo keep > "$T/victim/f"
ln -s "$T/victim" "$T/c/etc"; mkdir -p "$T/c2/etc" "$T/c2/var/lib/console-runner"
ln -s "$T/victim" "$T/c2/etc/console-runner"
if ! unin "$T/c2" && grep -q "refusing symlink" "$T/err" &&
  [ -f "$T/victim/f" ] && [ -d "$T/c2/var/lib/console-runner" ]
then ok "symlinked etc/console-runner: refused, victim and other paths kept"
else bad "symlinked etc/console-runner: refused, victim and other paths kept"; fi
if ! unin "$T/c" && [ -f "$T/victim/f" ]
then ok "symlinked parent: refused, victim kept"
else bad "symlinked parent: refused, victim kept"; fi

mkdir -p "$T/e/dev/shm" "$T/e/etc/console-runner"
ln -s "$T/victim" "$T/e/dev/shm/cred-console-runner"
if ! unin "$T/e" && grep -q "refusing symlink" "$T/err" &&
  [ -f "$T/victim/f" ] && [ -d "$T/e/etc/console-runner" ]
then ok "symlinked dev/shm/cred-console-runner: refused, target and other paths kept"
else bad "symlinked dev/shm/cred-console-runner: refused, target and other paths kept"; fi

# Session check (#3962): fake runuser drops "-u USER --" and runs the rest.
printf '#!/bin/sh\nshift 3\nexec "$@"\n' > "$T/runuser"; chmod +x "$T/runuser"
fakepod() { printf '#!/bin/sh\n%s\n' "$1" > "$T/podman"; chmod +x "$T/podman"; }
unp() { CR_ROOT=$1 RUNUSER=$T/runuser PODMAN=$T/podman sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }
mkdir "$T/d"; inst "$T/d"; before=$(find "$T/d" | sort | sha256sum)
fakepod 'echo console-session-abc123'
if ! unp "$T/d" && [ "$(wc -l < "$T/err")" = 1 ] &&
  grep -q "console-session-abc123" "$T/err" && grep -q "start-console-session.sh stop" "$T/err" &&
  [ "$before" = "$(find "$T/d" | sort | sha256sum)" ]
then ok "running session: refused, one line, names it and the stop command, nothing removed"
else bad "running session: refused, one line, names it and the stop command, nothing removed"; fi
fakepod 'exit 1'
if ! unp "$T/d" && grep -q "session check failed" "$T/err" &&
  [ "$before" = "$(find "$T/d" | sort | sha256sum)" ]
then ok "podman ps fails: refused, nothing removed"
else bad "podman ps fails: refused, nothing removed"; fi
fakepod 'echo console-session-abc123'
if unp "$T/d" --dry-run && grep -q "real run would refuse" "$T/out" &&
  grep -q console-session-abc123 "$T/out" && [ "$before" = "$(find "$T/d" | sort | sha256sum)" ]
then ok "dry run with a session: says the real run would refuse, removes nothing"
else bad "dry run with a session: says the real run would refuse, removes nothing"; fi
fakepod 'exit 0'
if unp "$T/d" && [ ! -e "$T/d/var/lib/console-runner" ] && [ ! -e "$T/d/etc/console-runner" ] &&
  [ ! -e "$T/d/usr/local/lib/console-runner" ]
then ok "no session: the three dirs are removed"
else bad "no session: the three dirs are removed"; fi
if unp "$T/d"; then ok "second uninstall with a session check exits 0"
else bad "second uninstall with a session check exits 0"; fi

if [ "$(id -u)" != 0 ]; then
  if sh "$S" --dry-run >"$T/out" 2>&1 && grep -q "would remove user console-runner" "$T/out"
  then ok "dry run without CR_ROOT and root names the user"
  else bad "dry run without CR_ROOT and root names the user"; fi
  if ! sh "$S" >/dev/null 2>&1; then ok "non-root real run refused"
  else bad "non-root real run refused"; fi
fi

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
