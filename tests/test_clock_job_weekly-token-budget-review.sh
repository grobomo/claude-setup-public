#!/bin/bash
# Test (#4008): weekly-token-budget-review prints top spenders and the weekly percent, and files one card per waste sign, on Monday only.
R=$(cd "$(dirname "$0")/.." && pwd)
j=$R/modules/clock/user-jobs.d/weekly-token-budget-review
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
NOW=1800000000
P=$T/p; mkdir -p "$P/agent-a" "$P/agent-b"
python3 -I - "$P" "$NOW" <<'PY'
import json, sys, datetime
P, now = sys.argv[1], int(sys.argv[2])
def t(off):
    return datetime.datetime.fromtimestamp(now - off, datetime.timezone.utc).isoformat()
def asst(i, off, tools, out=100):
    c = [{"type": "tool_use", "id": "u%s" % i, "name": n, "input": inp} for n, inp in tools]
    return {"timestamp": t(off), "message": {"role": "assistant", "id": "m%s" % i, "content": c,
            "usage": {"input_tokens": 10, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0, "output_tokens": out}}}
def res(i, off, text):
    return {"timestamp": t(off), "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": "u%s" % i, "content": text}]}}
a, b = [], []
for i in range(5):   # same call 5 times: 4 extra
    a.append(asst("r%d" % i, 3600 + i, [("Read", {"f": "x"})]))
for i in range(3):   # 3 hook blocks
    a.append(asst("h%d" % i, 3000 + i, [("Bash", {"command": "echo %d" % i})]))
    a.append(res("h%d" % i, 3000 + i, "PreToolUse hook blocked this call"))
for i in range(3):   # 3 refused posts
    b.append(asst("f%d" % i, 2000 + i, [("Bash", {"command": "gh post %d" % i})]))
    b.append(res("f%d" % i, 2000 + i, "post refused by the leak scan"))
for i in range(5):   # 5 polls
    b.append(asst("p%d" % i, 1000 + i, [("Bash", {"command": "sleep 30; ls %d" % i})]))
b.append(asst("old", 9 * 86400, [("Read", {"f": "old"})], out=999999))  # outside the week
for name, rows in (("agent-a/s1aaaaaaaa", a), ("agent-b/s2bbbbbbbb", b)):
    open("%s/%s.jsonl" % (P, name), "w").write("\n".join(json.dumps(r) for r in rows) + "\n")
PY
find "$P" -name "*.jsonl" -exec touch -d "@$NOW" {} +
printf '%s,10,40,0\n%s,20,90,0\n%s,5,70,0\n%s,5,99,0\n' $((NOW-3*86400)) $((NOW-2*86400)) $((NOW-86400)) $((NOW-9*86400)) >"$T/usage.csv"
cat >"$T/add" <<EOS
#!/bin/bash
echo "\$1" >>$T/cards
cat "\$2" >>$T/cards
EOS
chmod +x "$T/add"
run() { TB_DOW=$1 TB_NOW=$NOW TB_PROJECTS=$P TB_CSV=$T/usage.csv TB_BOARD=$T/add bash "$j" >"$T/out" 2>&1; }
run 2; [ ! -e "$T/cards" ] && [ ! -s "$T/out" ] && ok "Tuesday files and prints nothing" || no "Tuesday ran"
run 1
cat "$T/out"
grep -q '^Top agents:' "$T/out" && grep -q -- '- agent-a: ' "$T/out" && ok "top agents named" || no "top agents"
grep -q -- '- agent-a/s1aaaaaa' "$T/out" && ok "top sessions named" || no "top sessions"
grep -q 'peak 90% (now 70%), 10% unused' "$T/out" && ok "percent of weekly limit (old row ignored)" || no "percent"
grep -q '999999' "$T/out" && no "old log counted" || ok "logs older than 7 days ignored"
[ "$(grep -c '^Cut token waste' "$T/cards")" = 3 ] && ok "cap of 3 cards (4 signs present)" || no "card count"
grep -q '^Cut token waste: repeat_call (440 tokens' "$T/cards" && ok "measured saving: 4 extra replies" || no "saving"
grep -q 'Weekly limit: peak 90%' "$T/cards" && ok "card carries the summary" || no "card summary"
# each sign alone-ish: one agent at a time, so the cap does not hide a sign
mkdir -p "$T/pa" "$T/pb"; ln -s "$P/agent-a" "$T/pa/agent-a"; ln -s "$P/agent-b" "$T/pb/agent-b"
one() { rm -f "$T/cards"; TB_DOW=1 TB_NOW=$NOW TB_PROJECTS=$1 TB_CSV=$T/usage.csv TB_BOARD=$T/add bash "$j" >/dev/null 2>&1; }
one "$T/pa"
for s in repeat_call hook_block; do grep -q "^Cut token waste: $s" "$T/cards" && ok "card for $s" || no "card for $s"; done
one "$T/pb"
for s in refused_post idle_poll; do grep -q "^Cut token waste: $s" "$T/cards" && ok "card for $s" || no "card for $s"; done
# no csv -> no crash
rm -f "$T/cards"; TB_CSV=$T/none TB_DOW=1 TB_NOW=$NOW TB_PROJECTS=$P TB_BOARD=$T/add bash "$j" >"$T/out" 2>&1 && grep -q 'no usage-limits.csv rows' "$T/out" && ok "missing csv handled" || no "missing csv"
# a clean week: no card
rm -f "$T/cards"; mkdir -p "$T/q/x"; echo '{}' >"$T/q/x/s.jsonl"
TB_DOW=1 TB_NOW=$NOW TB_PROJECTS=$T/q TB_CSV=$T/usage.csv TB_BOARD=$T/add bash "$j" >/dev/null 2>&1; [ ! -e "$T/cards" ] && ok "no waste: no card" || no "clean week filed"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
