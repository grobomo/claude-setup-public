#!/bin/bash
# #4091: test_no_orphan_tests.sh must not start a program with a big
# argv. Under sudo log_subcmds every exec is logged with its argv
# (RCA 0041); the old guard ran grep with ~53 KB per test file.
# Wrappers for grep, cat, awk, ls, git, python3 first on PATH record
# each call's argv bytes; any call over 4096 bytes fails.
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
log=$T/argv.log; : > "$log"
for p in grep cat awk ls git python3; do
  real=$(command -v "$p") || continue
  cat > "$T/$p" <<W
#!/bin/bash
b=0; for a in "\$@"; do b=\$((b+\${#a}+1)); done
echo "\$b $p" >> "$log"
exec "$real" "\$@"
W
  chmod +x "$T/$p"
done
fail=0
out=$(PATH="$T:$PATH" bash "$R/tests/test_no_orphan_tests.sh" 2>&1)
rc=$?
calls=$(wc -l < "$log")
big=$(awk '$1>4096' "$log")
if [ -n "$big" ]; then
  echo "FAIL exec over 4096 bytes of argv:"
  printf '%s\n' "$big" | sort -rn | head -3
  fail=1
else
  echo "ok   no exec over 4096 bytes ($calls calls)"
fi
case $out in
  "ok: "*" test files, none orphaned") echo "ok   guard output unchanged ($out)" ;;
  *) echo "FAIL guard output: $out (rc $rc)"; fail=1 ;;
esac
if [ "$calls" -lt 50 ]; then echo "ok   few execs"
else echo "FAIL $calls execs (one per item?)"; fail=1; fi
exit $fail
