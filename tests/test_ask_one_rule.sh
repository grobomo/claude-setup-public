#!/bin/bash
# #2684: board, secretary, report-ask-answers and the comms app
# share ask_rules.ASK: CRLF end counts, mid-line marker does not.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1: $out"; fail=$((fail+1)); fi; }
# run NAME: loads each tool and prints "crlf mid" as 1/0
out=$(python3 -I - "$ROOT" <<'PY'
import sys, importlib.machinery as m, importlib.util as u
root = sys.argv[1]
sys.path.insert(0, root + "/modules/comms-app")
import ask_rules
crlf = "Pick one. <!-- ask: a|b -->\r\nmore"
mid = "see <!-- ask: a|b --> quoted here"
def load(n):
    l = m.SourceFileLoader(n.replace("-", "_"), root + "/tools/" + n)
    s = u.spec_from_loader(l.name, l); mod = u.module_from_spec(s)
    l.exec_module(mod); return mod
print("app", bool(ask_rules.ASK.search(crlf)), bool(ask_rules.ASK.search(mid)))
b = load("board")
print("board", b.has_ask(crlf), b.has_ask(mid))
s = load("secretary")
print("sec", bool(s.ASK_RX.search(crlf)), bool(s.ASK_RX.search(mid)))
r = load("report-ask-answers")
print("rep", bool(r.ASK.search(crlf)), bool(r.ASK.search(mid)))
print("same", s.ASK_RX is ask_rules.ASK, r.ASK is ask_rules.ASK)
PY
)
for k in app board sec rep; do
  check "$k: CRLF ask counts, mid-line does not" 'echo "$out" | grep -qx "$k True False"'
done
check "shared object" 'echo "$out" | grep -qx "same True True"'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
