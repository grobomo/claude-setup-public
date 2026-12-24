#!/bin/bash
# Tests for tools/spike-claude-p-caps (#2717) with a stub claude.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
S=$T/claude
cat >"$S" <<'EOS'
#!/bin/bash
if [ "$1" = --help ]; then echo "  --max-budget-usd <n>  cap"; exit 0; fi
case "$*" in
 *--max-turns*) echo "error: unknown option '--max-turns'"; exit 1;;
 *--max-budget-usd*) echo "Error: Exceeded max budget"; exit 1;;
 *trees*) sleep 5;;
esac
echo ok
EOS
chmod +x "$S"
O=$(CLAUDE=$S "$D/tools/spike-claude-p-caps")
t "max-turns rejected" 'grep -q "^--max-turns: in-help=no result=rejected" <<<"$O"'
t "budget enforced" 'grep -q "^--max-budget-usd: in-help=yes result=enforced" <<<"$O"'
t "timeout enforced" 'grep -q "^timeout: .*result=enforced rc=124" <<<"$O"'
printf '#!/bin/bash\n[ "$1" = --help ] && exit 0\necho "Not logged in"; exit 1\n' >"$S"
O=$(CLAUDE=$S "$D/tools/spike-claude-p-caps")
t "not logged in is unverified" 'grep -q "^--max-budget-usd:.*unverified-not-logged-in" <<<"$O"'
exit $fail
