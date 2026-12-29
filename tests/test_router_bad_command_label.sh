#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings (OUT is read there)
# #4102: the router's bad-command alarm (#4036) must file a card with labels
# that exist. It used --label P0, a label the board repo never has, so gh
# issue create failed and no card came. The fake gh here refuses an unknown
# label like the real one; only labels made by `gh label create` exist.
# Also: the warning shows rc and the stderr tail first. Offline.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/sd"; : >"$T/snap"; : >"$T/labels"
cat >"$T/bin/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
T = os.environ["T"]
open(T + "/gh.log", "a").write(" ".join(a) + "\n")
have = set(open(T + "/labels").read().split())
if a[:2] == ["label", "create"]:
    open(T + "/labels", "a").write(a[2] + "\n")
elif a[:2] == ["issue", "create"]:
    want = [a[i + 1] for i, x in enumerate(a) if x == "--label"]
    bad = [w for w in want if w not in have and w != "by-claude"]
    if bad or os.path.exists(T + "/down"):
        sys.stderr.write("could not add label: '%s' not found\n" % (bad or ["x"])[0])
        sys.exit(1)
    print("https://example.invalid/o/x/issues/99")
elif a[:2] == ["project", "item-add"]:
    print(json.dumps({"id": "I99"}))
elif a[:2] == ["api", "graphql"]:
    print(json.dumps({"data": {"viewer": {"projectV2": {"id": "P1", "field": {"id": "F1", "options": [
        {"name": n, "id": "o" + n[:2]} for n in ("Now", "Queued", "Done", "Verify")]}}}}}))
elif a[:2] == ["issue", "list"]:
    print("[]")
G
chmod +x "$T/bin/gh"
export T D GH=$T/bin/gh BOARD_SNAPSHOT=$T/snap BOARD_CARDS_TTL=0 GH_LIMIT_DIR=$T/gl
export SECRETARY_DB=$T/none.db STATE_DIR=$T/sd REFLECT_ENV=$T/none.env LINK_REPO=
export BOARD_CONFIG=$T/board.env BOARD_SEEN=$T/seen ROUTE_BOARD_CMD=$D/tools/board
printf "REPO=o/worker\nPROJECT_OWNER=@me\nPROJECT=1\nDOING=1\n" >"$T/board.env"
unset REPO MANAGER_REPO
# by-claude is made by tools/board (ensure_by_claude); count it as existing
echo by-claude >>"$T/labels"
OUT=$(python3 -I - <<'PY' 2>&1
import importlib.machinery as m, importlib.util as u, os
D, T = os.environ["D"], os.environ["T"]
l = m.SourceFileLoader("ro", os.path.join(D, "tools/route-cards-to-workers"))
ro = u.module_from_spec(u.spec_from_loader("ro", l)); l.exec_module(ro)
def router():
    r = ro.Router.__new__(ro.Router)
    r.dry, r.bad_cmd, r.card_by_num = False, set(), {}
    return r
def log():
    return open(T + "/gh.log").read() if os.path.exists(T + "/gh.log") else ""
router().bad_command("h1", "caps")
creates = [x for x in log().splitlines() if x.startswith("issue create")]
print("CARD", len(creates), creates[-1] if creates else "")
open(T + "/down", "w").close()
open(T + "/gh.log", "w").close()
router().bad_command("h2", "caps")
PY
)
t "B1 bad command: one issue create" '[ "$(grep -c "^CARD 1 " <<<"$OUT")" = 1 ]'
t "B2 the card has no label that does not exist" '! grep -q "^CARD.*--label P0" <<<"$OUT"'
t "B3 the card has the manager label" 'grep -q "^CARD.*--label manager" <<<"$OUT"'
t "B4 only the failing run warns (one warning)" '[ "$(grep -c "bad-command card not created" <<<"$OUT")" = 1 ]'
t "B5 failure warning starts with rc and stderr" 'grep -q "not created: rc=1 .*not found" <<<"$OUT"'
t "B6 failure warning does not carry the body" '! grep -q "not created:.*Plan:" <<<"$OUT"'
echo "$pass passed, $fail failed"
[ $fail = 0 ]
