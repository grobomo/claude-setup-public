#!/bin/bash
# #3446: the jump-mutant step of take-screenshots.sh works from any
# cwd (cd "$R", #3438), and each mutant row names a real FAIL line.
# A fake repo with a stub run-mutation records its cwd and args.
src=$(cd "$(dirname "$0")/.." && pwd)
S=$src/modules/comms-app/tests
F=$(mktemp -d); trap 'rm -rf "$F"' EXIT
mkdir -p "$F/tools" "$F/modules/comms-app/tests"
cat > "$F/tools/run-mutation" <<'X'
#!/bin/bash
pwd > "$(dirname "$0")/seen"; printf '%s\n' "$@" >> "$(dirname "$0")/seen"
X
chmod +x "$F/tools/run-mutation"
cp "$S/jump-button-mutants.tsv" "$F/modules/comms-app/tests/"
# the step = from the "R=" line to the first line ending "|| rc=1"
# shellcheck disable=SC2016
sed -n '/^R=\$(cd "\$H/,/|| rc=1$/p' "$S/take-screenshots.sh" > "$F/step"
fails=0
ok() { if [ "$2" = y ]; then echo "PASS  $1"; else echo "FAIL  $1"; fails=1; fi; }
H=$F/modules/comms-app/tests T=/t; export H T
# shellcheck disable=SC2034,SC1090
(cd /tmp && rc=0 && . "$F/step")
ok "1 step ran run-mutation" "$([ -s "$F/tools/seen" ] && echo y)"
ok "2 run from the repo root, not /tmp" "$([ "$(head -1 "$F/tools/seen")" = "$F" ] && echo y)"
ok "3 --file is the absolute mutants path" "$(grep -qx "$F/modules/comms-app/tests/jump-button-mutants.tsv" "$F/tools/seen" && echo y)"
ok "4 test command path is repo-relative" "$(grep -qx 'modules/comms-app/tests/take-screenshots.sh' "$F/tools/seen" && echo y)"
while read -r e; do
  ok "5 FAIL text '$e' exists in the jump test" "$(grep -q "FAIL" "$S/test_chat_jump_button.py" && grep -q "$e" "$S/test_chat_jump_button.py" && echo y)"
done < <(sed -n 's/^# expect-FAIL: //p' "$S/jump-button-mutants.tsv")
ok "6 each mutant row has an expect line" "$([ "$(grep -c '^# expect-FAIL' "$S/jump-button-mutants.tsv")" = "$(grep -vc '^#' "$S/jump-button-mutants.tsv")" ] && echo y)"
exit $fails
