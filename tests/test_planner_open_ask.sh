#!/bin/bash
# #3457: a planner post refused for an open ask repeats the marker.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
cat > "$T/say" <<EOF2
#!/bin/sh
echo x >> $T/calls
if tail -n1 "\$5" | grep -q '^<!-- ask: '; then
  cp "\$5" $T/posted.md; exit 0
fi
printf 'secretary: refused: would hide the\nopen question on o/r#1728\n' >&2
exit 2
EOF2
chmod +x "$T/say"
echo '<!-- ask: A | B -->' > "$T/mk.txt"
run() { # $1 = open-ask cmd
  rm -f "$T/calls" "$T/posted.md"; printf 'body\n' > "$T/d.md"
  PLANNER_POST_CMD="$T/say" PLANNER_OPEN_ASK_CMD="$1" python3 -I -c "
import importlib.machinery as m, sys
sys.argv=['x']
l=m.SourceFileLoader('p','$D/modules/runner/start-planner-run')
p=type(sys)('p'); p.__file__='$D/modules/runner/start-planner-run'; l.exec_module(p)
c,e=p.post_file(1728,'$T/d.md'); print(c); sys.exit(c)
" > "$T/out" 2>&1; echo $? > "$T/rc"
}
run "cat $T/mk.txt"
[ "$(cat "$T/rc")" = 0 ] && ok "exit 0" || no "exit 0"
[ "$(wc -l < "$T/calls")" = 2 ] && ok "one retry" || no "one retry"
[ "$(tail -n1 "$T/posted.md")" = '<!-- ask: A | B -->' ] && ok "marker last" || no "marker last"
run "true"
[ "$(cat "$T/rc")" = 2 ] && ok "no marker: refusal returned" || no "no marker: refusal returned"
[ "$(wc -l < "$T/calls")" = 1 ] && ok "no marker: no retry" || no "no marker: no retry"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$POA_MUT" ]; then
  r=$("$M" modules/runner/start-planner-run 'f.write(f"\n{m}\n")' 'pass' -- env POA_MUT=1 bash tests/test_planner_open_ask.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: caught" || no "mutation: caught"
fi
exit $fail
