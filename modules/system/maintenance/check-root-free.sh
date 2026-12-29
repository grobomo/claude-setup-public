#!/bin/sh
# check-root-free.sh [MIN_MB] (#4087): exit 1 unless / has at least
# MIN_MB (default 1024) free. First step of wiki/queue/3998.steps: a dnf
# update on a full root can leave half-installed packages. Read-only.
# Env (tests): ROOT_PATH (/).
min=${1:-1024}
case $min in *[!0-9]*|"") echo "check-root-free: MIN_MB must be a number"; exit 2 ;; esac
free=$(df -Pm "${ROOT_PATH:-/}" | awk 'NR==2 {print $4}')
if [ "${free:-0}" -ge "$min" ]; then echo "root free ${free} MB (need $min): ok"; exit 0; fi
echo "root free ${free:-0} MB, need $min: stopping, free space first"; exit 1
