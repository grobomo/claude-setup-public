#!/bin/bash
# read-newest-failed-unit-run: output, and one shared deadline (#3964)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S=$PWD/modules/runner/read-newest-failed-unit-run
cat > "$T/journalctl" <<'F'
#!/bin/bash
sleep "${FAKE_SLEEP:-0}"
case "$*" in
 *json*) echo '{"USER_INVOCATION_ID":"abc"}';;
 *) echo "run lines";;
esac
F
chmod +x "$T/journalctl"
out=$(PATH=$T:$PATH "$S" u.service) || { echo FAIL rc; exit 1; }
[ "$out" = "run lines" ] || { echo "FAIL out: $out"; exit 1; }
# two calls of 3 s each: total 6 s > 4 s cap, must stop near 4 s
st=$(date +%s)
FAKE_SLEEP=3 PATH=$T:$PATH "$S" u.service >/dev/null 2>&1
el=$(( $(date +%s) - st ))
[ "$el" -le 5 ] || { echo "FAIL took ${el}s"; exit 1; }
echo PASS
