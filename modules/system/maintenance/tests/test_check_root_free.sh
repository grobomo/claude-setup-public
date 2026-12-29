#!/bin/sh
# Test (#4087): check-root-free.sh passes with a tiny need, fails with a huge one.
S=$(cd "$(dirname "$0")/.." && pwd)/check-root-free.sh
f=0
sh "$S" 1 >/dev/null || { echo "FAIL ok case"; f=1; }
sh "$S" 999999999 >/dev/null && { echo "FAIL low-space case"; f=1; }
sh "$S" abc >/dev/null 2>&1; [ $? -eq 2 ] || { echo "FAIL bad arg"; f=1; }
[ $f -eq 0 ] && echo "3 passed"; exit $f
