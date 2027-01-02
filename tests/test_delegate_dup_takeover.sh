#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/delegate (#4961): a second fix-cap takeover of the same PR is
# refused while a card or pending ledger row for it is open.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/state REVIEW_DIR=$T/rev
mkdir -p "$REVIEW_DIR"
cat > "$T/cards" <<'EOS'
#!/bin/bash
echo '[{"number":4909,"title":"dl-9c474cc6: take over PR 4321","body":"PR 4321 is past its fix cap"},{"number":5,"title":"other","body":"PR 4322 is past its fix cap"}]'
EOS
chmod +x "$T/cards"
export DELEGATE_OPEN_CARDS=$T/cards
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
rows() { wc -l < "$STATE_DIR/delegate.jsonl" 2>/dev/null || echo 0; }
J="take over PR 4321 past its fix cap: fix the stat. RCA: none because the cause is plain"
err=$(tools/delegate --draft "$J" 2>&1 >/dev/null); rc=$?
[ $rc = 2 ] && ok "dup card refused" || no "rc=$rc"
case $err in *4909*dl-9c474cc6*) ok "names card and key";; *) no "msg: $err";; esac
[ "$(rows)" = 0 ] && ok "no row" || no "row written"
tools/delegate --draft --also-open "$J" >/dev/null; rc=$?
[ $rc = 0 ] && ok "--also-open files it" || no "also rc=$rc"
# card list now empty: the pending ledger row alone blocks
printf '#!/bin/bash\necho []\n' > "$T/cards"
err=$(tools/delegate --draft "$J" 2>&1 >/dev/null); rc=$?
[ $rc = 2 ] && ok "pending ledger row refused" || no "ledger rc=$rc"
case $err in *"ledger row dl-"*) ok "names ledger key";; *) no "msg: $err";; esac
key=$(head -1 "$STATE_DIR/delegate.jsonl" | python3 -I -c 'import json,sys;print(json.load(sys.stdin)["key"])')
tools/delegate --done "$key" >/dev/null
tools/delegate --draft "$J" >/dev/null; rc=$?
[ $rc = 0 ] && ok "done row no longer blocks" || no "after done rc=$rc"
tools/delegate --draft "take over PR 4399 past its fix cap: x. RCA: none because the cause is plain" >/dev/null; rc=$?
[ $rc = 0 ] && ok "other PR fine" || no "other rc=$rc"
exit $fail
