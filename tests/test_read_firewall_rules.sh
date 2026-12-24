#!/bin/bash
# shellcheck disable=SC2016,SC2317  # eval strings
# tests/test_read_firewall_rules.sh (#2797)
# Runs modules/firewall-read/read-firewall-rules.sh NOT as root with
# fake firewall-cmd and nft on PATH.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/firewall-read/read-firewall-rules.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
mkdir "$T/bin"
cat > "$T/bin/firewall-cmd" <<'Y'
#!/bin/sh
echo "firewall-cmd $*" >> "$LOG"
case "$*" in
  --list-all) echo "public (active)"; echo "  ports: 8443/tcp";;
  "--direct --get-all-rules") [ "${FAKE_DIRECT:-}" = fail ] && exit 2; :;;
  *) echo "unexpected: $*"; exit 9;;
esac
Y
cat > "$T/bin/nft" <<'Y'
#!/bin/sh
echo "nft $*" >> "$LOG"
[ "$*" = "list ruleset" ] || exit 9
echo "table inet firewalld {"; echo "}"
Y
chmod +x "$T/bin/"*
go() { : > "$T/log"; PATH=$T/bin:$PATH LOG=$T/log \
  FWREAD_TEST=1 "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; }
rc() { cat "$T/rc"; }

go sh "$S"
ok "good run exits 0" '[ "$(rc)" = 0 ]'
ok "three labeled sections in order" '[ "$(grep "^== " "$T/out" | cut -c4-5 | tr -d " \n")" = 123 ]'
ok "list-all output shown" 'grep -q "ports: 8443/tcp" "$T/out"'
ok "nft ruleset shown" 'grep -q "table inet firewalld" "$T/out"'
ok "only the three read commands ran" '[ "$(cat "$T/log")" = "$(printf "firewall-cmd --list-all\nfirewall-cmd --direct --get-all-rules\nnft list ruleset")" ]'
ok "says READ OK" 'grep -q "READ OK" "$T/out"'

FAKE_DIRECT=fail go sh "$S"
ok "failed section: exit 1, still all three" '[ "$(rc)" = 1 ] && grep -q "rc 2" "$T/out" && grep -q "^== 3" "$T/out" && grep -q "READ FAILED" "$T/out"'

go sh "$S" extra
ok "arguments refused, nothing run" '[ "$(rc)" = 1 ] && [ ! -s "$T/log" ]'

ln -s "$S" "$T/link"; go sh "$T/link"
ok "symlinked script refused" '[ "$(rc)" = 1 ] && grep -q symlink "$T/out"'

go env -u FWREAD_TEST sh "$S"
ok "without FWREAD_TEST as non-root: refused" '[ "$(rc)" = 1 ] && grep -q "run as root" "$T/out" && [ ! -s "$T/log" ]'

ok "script has no write commands" '! grep -nE "(^|[^-])(--add|--remove|--permanent|--reload|>[^&/]| rm | tee )" "$S" | grep -v "^ *#"'
ok "steps file: no unpinned dependency" 'python3 -I "$D/tools/check-steps-pins" --root "$D" "$D/wiki/queue/2797.steps" >/dev/null'
ok "steps file sha256 matches the script" '[ "$(awk '"'"'$1=="gsu-file"{print $4}'"'"' "$D/wiki/queue/2797.steps")" = "$(sha256sum "$S" | cut -d" " -f1)" ]'

[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
