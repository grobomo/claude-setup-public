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
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
