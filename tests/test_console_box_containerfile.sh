#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Lint the console box Containerfile (#4826): base by digest that the
# inventory row lists, hash-pinned pip, no playwright, USER runner.
# Usage: test_console_box_containerfile.sh [CONTAINERFILE]
# Bad copies in a temp dir prove each check can fail (mutation cases).
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
real=${1:-$root/modules/console-runner/Containerfile}
deps=$root/wiki/inventory/dependencies.md
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0

# lint FILE: prints one FAIL line per problem, exit 1 if any.
lint() {
  local f=$1 bad=0 row joined line d last
  row=$(grep -m1 '^| AlmaLinux base image' "$deps")
  [ -n "$row" ] || { echo "FAIL: no AlmaLinux base image row in dependencies.md"; bad=1; }
  # join backslash continuations, drop comments
  joined=$(sed -e ':a' -e '/\\$/{N;s/\\\n/ /;ba}' "$f" | grep -v '^[[:space:]]*#')
  while IFS= read -r line; do
    case $line in
      FROM\ *)
        d=$(printf '%s\n' "$line" | grep -o '@sha256:[0-9a-f]\{64\}' | head -1)
        if [ -z "$d" ]; then echo "FAIL: FROM without sha256 digest: $line"; bad=1
        elif ! printf '%s' "$row" | grep -qF "${d#@sha256:}"; then
          echo "FAIL: FROM digest not in the AlmaLinux base image row: $line"; bad=1
        fi ;;
    esac
  done <<<"$joined"
  grep -q '^FROM ' <<<"$joined" || { echo "FAIL: no FROM line"; bad=1; }
  if grep -E '(^|[^a-z])pip3? +install' <<<"$joined" | grep -qv -- '--require-hashes'; then
    echo "FAIL: pip install without --require-hashes"; bad=1
  fi
  if grep -qi 'playwright' <<<"$joined"; then
    echo "FAIL: playwright in the box"; bad=1
  fi
  last=$(grep '^USER ' <<<"$joined" | tail -1)
  [ "$last" = "USER runner" ] || { echo "FAIL: last USER is '${last:-none}', not runner"; bad=1; }
  return $bad
}

if out=$(lint "$real"); then echo "ok: $real passes"
else echo "$out"; fails=$((fails+1)); fi

# Mutation cases: each bad copy must be refused.
mk() { # NAME SED-EXPR
  sed -e "$2" "$real" >"$tmp/$1"
  if cmp -s "$real" "$tmp/$1"; then echo "FAIL: case $1 changed nothing"; fails=$((fails+1)); return; fi
  if lint "$tmp/$1" >/dev/null; then echo "FAIL: bad copy '$1' was accepted"; fails=$((fails+1))
  else echo "ok: bad copy '$1' refused"; fi
}
mk tag-from        's|^FROM .*|FROM docker.io/library/almalinux:10|'
mk other-digest    's|^\(FROM .*@sha256:\)[0-9a-f]\{64\}|\1'"$(printf '0%.0s' $(seq 64))"'|'
mk pip-no-hashes   's|^COPY console_runner.py.*|RUN pip install requests|'
mk playwright      's|^COPY console_runner.py.*|RUN python3 -m playwright install chromium|'
mk user-root       's|^USER runner|USER root|'
mk pip-continued   's|^COPY console_runner.py.*|RUN pip install \\\n   requests|'
# a pip line WITH --require-hashes must pass
sed 's|^COPY console_runner.py.*|RUN pip install --require-hashes -r /opt/req.txt|' "$real" >"$tmp/pip-ok"
if lint "$tmp/pip-ok" >/dev/null; then echo "ok: hash-pinned pip accepted"
else echo "FAIL: hash-pinned pip refused"; fails=$((fails+1)); fi

if [ "$fails" = 0 ]; then echo "PASS"; else echo "$fails failure(s)"; exit 1; fi
