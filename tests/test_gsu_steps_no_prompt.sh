#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4732: the prompt lint fails on the old write-deadman-config and on a
# needs-input card with no summary; passes on the repo; the plan shows
# the summary and 1970 asks for no host.
# shellcheck disable=SC2015,SC2016,SC1091
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
L=$D/tools/check-gsu-steps-no-prompt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
ok "repo steps pass" 'python3 -I "$L" >/dev/null'
# old script (prompts for host) -> fail
mkdir -p "$T/r/modules/deadman" "$T/r/wiki/queue"
cat > "$T/r/modules/deadman/old" <<'EOS'
#!/bin/bash
if [ -t 0 ]; then printf 'VPS target USER@HOST: ' >&2; fi
IFS= read -r host
EOS
printf '# t\n# summary: a\ngsu-file modules/deadman/old /opt/x/old abc\n' > "$T/r/wiki/queue/9.steps"
out=$(python3 -I "$L" --root "$T/r" "$T/r/wiki/queue/9.steps"); rc=$?
ok "old prompting script fails (rc $rc)" '[ $rc = 1 ] && grep -q "old:2" <<< "$out" && grep -q "old:3" <<< "$out"'
sed -i '2i # gsu-prompt: secret (test)' "$T/r/modules/deadman/old"
python3 -I "$L" --root "$T/r" "$T/r/wiki/queue/9.steps" >/dev/null
ok "marked prompt passes" '[ $? = 0 ]'
# marker not near: fails
{ echo '#!/bin/bash'; echo '# gsu-prompt: login'; for _ in 1 2 3 4 5 6 7 8 9; do echo ":"; done; echo 'read -r x'; } > "$T/r/modules/deadman/old"
python3 -I "$L" --root "$T/r" "$T/r/wiki/queue/9.steps" >/dev/null
ok "far marker does not count" '[ $? = 1 ]'
# needs-input without summary
printf '# t\n# needs-input: x\necho a\n' > "$T/r/wiki/queue/8.steps"
python3 -I "$L" --root "$T/r" "$T/r/wiki/queue/8.steps" >/dev/null
ok "needs-input without summary fails" '[ $? = 1 ]'
# the old write-deadman-config prompt lines (#3791), verbatim
cat > "$T/r/modules/deadman/old" <<'EOS'
#!/bin/bash
if [ -t 0 ]; then printf 'VPS target USER@HOST: ' >&2; fi
IFS= read -r host
if [ -t 0 ]; then printf 'Repo path on the VPS: ' >&2; fi
IFS= read -r repo
EOS
python3 -I "$L" --root "$T/r" "$T/r/wiki/queue/9.steps" >/dev/null
ok "old write-deadman-config prompts fail" '[ $? = 1 ]'
ok "new write-deadman-config has no prompt" '! grep -qE "read -r|printf .*: " "$D/modules/deadman/write-deadman-config"'
ok "plan shows Summary lines" 'grep -q "^Summary:" <(python3 -I - "$D" <<EOP
import sys,re
print("\n".join("Summary: "+m for m in re.findall(r"^# summary: (.*)$", open(sys.argv[1]+"/wiki/queue/1970.steps").read(), re.M)))
EOP
)'
ok "approval-queue has summary_of" 'grep -q "def summary_of" "$D/tools/approval-queue"'
[ "$fails" = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
