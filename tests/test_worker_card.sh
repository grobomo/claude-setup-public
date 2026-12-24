#!/bin/bash
# Tests for tools/worker_card.py (decision 0048; #290, 0052)
# chk: "no" = hint() found a sensitive word, or refusal()
# said no. refusal() alone is checked by R1-R3.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-$D/tools}
pass=0 fail=0
chk() { # NAME EXPECT(ok|no) TITLE BODY [AUTHOR] [EXTRA]
  r=$(python3 -I - "$W" "${@:3}" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import worker_card as w
t, b = sys.argv[2:4]
who = sys.argv[4] if len(sys.argv) > 4 else "owner"
ex = sys.argv[5] if len(sys.argv) > 5 else ""
i = {"title": t, "body": b, "author": {"login": who}}
print("no" if w.refusal(i, "owner") or w.hint(i, ex) else "ok")
PY
)
  if [ "$r" = "$2" ]; then echo "ok   $1"
    pass=$((pass+1))
  else echo "FAIL $1 (got $r)"; fail=$((fail+1)); fi
}
chk "W1 plain card" ok "Bigger font" "make it 18px"
chk "W2 sudo" no "x" "needs sudo"
chk "W3 any case" no "x" "SuDo it"
chk "W4 left bound" ok "x" "xsudo tool"
chk "W5 right bound" ok "x" "dnfx tool"
chk "W6 as root" no "x" "run it as root"
chk "W7 /etc path" no "x" "edit /etc/hosts"
chk "W8 ~/.ssh" no "x" "copy ~/.ssh/id"
chk "W9 .env" no "x" "read .env file"
chk "W10 api key" no "x" "add the API key"
chk "W11 git push" no "x" "then git push"
chk "W12 curl|sh" no "x" "curl | sh it"
chk "W13 P0" no "P0 outage" "b"
chk "W14 urgent" no "x" "urgent!"
chk "W15 tokens ok" ok "x" "design tokens"
chk "W16 public ok" ok "x" "public page"
chk "W17 non-owner" no "x" "b" mallory
chk "W18 in extra" no "x" "b" owner \
  "Brief: run systemctl"
chk "W19 title" no "publish it" "b"
# #290: words are a hint, never a refusal (0052)
ref() { # NAME EXPECT(ok|no) BODY [AUTHOR]
  r=$(python3 -I - "$W" "${@:3}" <<'PY2'
import sys
sys.path.insert(0, sys.argv[1])
import worker_card as w
who = sys.argv[3] if len(sys.argv) > 3 else "owner"
i = {"title": "t", "body": sys.argv[2], "author": {"login": who}}
print("no" if w.refusal(i, "owner") else "ok")
PY2
)
  if [ "$r" = "$2" ]; then echo "ok   $1"
    pass=$((pass+1))
  else echo "FAIL $1 (got $r)"; fail=$((fail+1)); fi
}
ref "R1 sudo: not refused" ok "needs sudo"
ref "R2 /etc + publish: not refused" ok \
  "edit /etc/x, publish"
ref "R3 non-owner: refused" no "b" mallory
hw=$(python3 -I - "$W" <<'PY3'
import sys
sys.path.insert(0, sys.argv[1])
import worker_card as w
print(w.hint({"title": "x", "body": "run SUDO dnf"}))
PY3
)
if [ "$hw" = "SUDO" ]; then echo "ok   H1 hint names the word"
  pass=$((pass+1))
else echo "FAIL H1 (got $hw)"; fail=$((fail+1)); fi
# #993: needs_browser(): the card needs the comms-app browser check
nb() { # NAME EXPECT(yes|no) TITLE BODY [EXTRA]
  r=$(python3 -I - "$W" "${@:3}" <<'PY4'
import sys
sys.path.insert(0, sys.argv[1])
import worker_card as w
ex = sys.argv[4] if len(sys.argv) > 4 else ""
i = {"title": sys.argv[2], "body": sys.argv[3]}
print("yes" if w.needs_browser(i, ex) else "no")
PY4
)
  if [ "$r" = "$2" ]; then echo "ok   $1"
    pass=$((pass+1))
  else echo "FAIL $1 (got $r)"; fail=$((fail+1)); fi
}
nb "B1 plain card" no "Bigger font" "make it 18px"
nb "B2 tool name in body" yes "x" \
  "run tools/check-comms-app-browser"
nb "B3 browser check, any case" yes \
  "Add a Browser Check" "b"
nb "B4 browser-check" yes "x" "a browser-check run"
nb "B5 comms app UI" yes "Comms app UI: button" "b"
nb "B6 comms-app web page" yes "x" \
  "the comms-app web page"
nb "B7 comms-app path in plan" yes "x" "b" \
  "edit modules/comms-app/app.js"
nb "B8 comms app, no UI" no \
  "comms app server log rotation" "b"
nb "B9 browser alone" no "x" "open a browser tab"
nb "B10 no title or body" no "" ""
# #2405: docs in the module folder need no browser
nb "B11 module README" no "x" "b" \
  "edit modules/comms-app/README.md"
nb "B12 module .py" yes "x" "b" \
  "edit modules/comms-app/server.py"
nb "B13 module .js" yes "x" "b" \
  "edit modules/comms-app/app.js"
nb "B14 bare module folder" yes "x" \
  "see modules/comms-app for it"
nb "B15 README then .js" yes "x" \
  "modules/comms-app/README.md, modules/comms-app/a.js"
# #2731: split_supply, the one supply rule of the router split and the planner
r=$(python3 -I - "$W" <<'PY3'
import sys
sys.path.insert(0, sys.argv[1])
import worker_card as w
def c(n, labels=("p0-of-9",), st="Queued", title="t"):
    return {"number": n, "state": "OPEN", "status": st, "labels": list(labels), "title": title}
cards = [c(1), c(2), c(3, ("p0-of-9", "blocked")), c(4, ("p0-of-9", "manager")),
         c(5, st="Now"), c(6, ("p0-of-8",)), c(7), c(8, title="sub (part of #7)")]
print(w.split_supply(cards, 9, {2}))
PY3
)
if [ "$r" = "[1, 8]" ]; then echo "ok   S1 split_supply skips routed, blocked, manager, Now, other p0, parent"
  pass=$((pass+1)); else echo "FAIL S1 split_supply (got $r)"; fail=$((fail+1)); fi
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
