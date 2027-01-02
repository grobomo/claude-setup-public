#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4981: during a GitHub GraphQL limit the router routes from the last
# good cards list (cap = block end, not 10 min) and re-checks each card
# over REST before it starts. R=path overrides the script (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
export R=${R:-$D/tools/route-cards-to-workers}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/st" "$T/gl" "$T/bin"
cat >"$T/bin/gh" <<'G'
#!/usr/bin/env bash
# fake `gh api repos/R/issues/N`: issue 7 open, 8 closed, 9 manager-held, 5 REST down
case "$2" in
*/issues/7) echo '{"state":"open","labels":[{"name":"p1"}]}';;
*/issues/8) echo '{"state":"closed","labels":[]}';;
*/issues/9) echo '{"state":"open","labels":[{"name":"manager"}]}';;
*) echo "HTTP 403 rate limit" >&2; exit 1;;
esac
G
chmod +x "$T/bin/gh"
echo 'REPO=work/board' >"$T/board.env"
echo '[{"number":7,"labels":["p1"]},{"number":8,"labels":["p1"]}]' >"$T/st/cards-json-cache.json"
touch -d "40 minutes ago" "$T/st/cards-json-cache.json"
printf 'echo "GraphQL: API rate limit already exceeded" >&2; exit 1\n' >"$T/bin/cards"
export STATE_DIR=$T/st GH_LIMIT_DIR=$T/gl BOARD_CONFIG=$T/board.env ROUTE_GH_CMD=$T/bin/gh
export ROUTE_FLAGS=$T/none ROUTE_CARDS_CMD="bash $T/bin/cards" CARDS=$T/bin/cards
python3 -I - <<'PY'
import importlib.machinery, importlib.util, os, time, sys
sys.dont_write_bytecode = True
l = importlib.machinery.SourceFileLoader("rt", os.environ["R"])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rt", l)); l.exec_module(m)
fails = 0
def ok(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name); fails += 0 if cond else 1
cmd = "bash " + os.environ["CARDS"]
def load():
    try: return m.load_cards(cmd)
    except m.CardsUnavailable as e: return str(e)
# 1 no block, error is a rate limit: cache 40 min old is usable (window 1 h)
ok("rate-limit error, 40 min cache: list used", isinstance(load(), list) and m.STALE_CARDS > 2000)
# 2 other failure, no block: the 10 min cap still drops it
m.CARDS_LIMIT_MAX_S = 600
ok("no block, cache 40 min: list dropped", isinstance(load(), str))
# 3 block file in the future: list kept until block end + grace
open(os.environ["GH_LIMIT_DIR"] + "/blocked-graphql", "w").write(str(time.time() + 1800))
ok("GraphQL block on, 40 min cache: list used", isinstance(load(), list))
# 4 block over long ago: dropped again
open(os.environ["GH_LIMIT_DIR"] + "/blocked-graphql", "w").write(str(time.time() - 3000))
ok("block ended 50 min ago: list dropped", isinstance(load(), str))
# 5 re-check over REST
ok("open card passes re-check", m.recheck_card(7) is None)
ok("closed card refused", "closed" in (m.recheck_card(8) or ""))
ok("manager-held card refused", "held" in (m.recheck_card(9) or ""))
ok("REST failure refuses", "failed" in (m.recheck_card(5) or ""))
# 6 start() uses it on a stale list
r = object.__new__(m.Router)
r.dry = False; r.workers = []; r.freed = set(); r.adopted = set(); r.acts = []
r.act = lambda *a: r.acts.append(a)
m.STALE_CARDS = 2400.0
ok("stale list: closed card not started", r.start("claude2", {"number": 8}, 0) is False
   and not r.acts)
m.STALE_CARDS = None
calls = []
m.recheck_card = lambda n: calls.append(n)
try:
    r.start("claude2", {"number": 8}, 0)
except Exception:
    pass  # a fresh list goes on into start's own steps, stubbed out here
ok("fresh list: no REST re-check", calls == [])
sys.exit(1 if fails else 0)
PY
