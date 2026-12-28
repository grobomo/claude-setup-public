#!/bin/bash
# Tests for tools/draft-weekly-process-note (#479): fake STATE_DIR and
# a fake gh (NOTE_PRS_CMD). NOW is fixed: 2026-12-14T00:00:00Z.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/tools/draft-weekly-process-note
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
NOW=1797206400
fails=0
check() {
  if [ "$2" = ok ]; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi
}
has() { grep -qF -- "$2" <<<"$1" && echo ok || echo no; }
run() { env -i PATH="$PATH" HOME="$T" STATE_DIR="$T/st" NOW=$NOW \
  NOTE_REPO=o/r NOTE_PRS_CMD="$T/gh" "$@" python3 -I "$S"; }

mkdir -p "$T/st"
python3 -I - "$T" "$NOW" <<'PY'
import sys, json, time
t, now = sys.argv[1], int(sys.argv[2])
import os
rd = t + "/st/routes"
os.makedirs(rd)
b = now - 7200
# card 1, 3: prompt mtime = run start; card 2: only .out (active time)
for n in (1, 3):
    f = rd + "/%d.prompt" % n
    open(f, "w").write("x")
    os.utime(f, (b, b))
open(rd + "/2.out", "w").write(
    '{"type":"system"}\n{"type":"result","duration_ms":1800000}\n\n')
iso = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(s))
prs = [
 {"number": 201, "headRefName": "claude3/1-a", "createdAt": iso(b+600),
  "mergedAt": iso(b+600+3600)},
 {"headRefName": "claude3/2-b", "createdAt": iso(b+1800),
  "mergedAt": iso(b+1800+600)},
 {"headRefName": "claude4/3-c", "createdAt": iso(b+1200),
  "mergedAt": iso(b+1200+1200)},
 {"headRefName": "claude3/9-old", "createdAt": iso(now-20*86400),
  "mergedAt": iso(now-19*86400)},
 {"headRefName": "claude1/8-bad", "createdAt": "bad", "mergedAt": "x"},
 {"headRefName": 5}]
open(t + "/prs.json", "w").write(json.dumps(prs))
R1 = now - 4 * 86400
R2 = now + 3 * 86400
open(t + "/st/usage-limits.csv", "w").write(
  f"{now-9*86400},1,5,{R1}\n{now-6*86400},1,86,{R1}\nbad line\n"
  f"{now-5*86400},1,76,{R1}\n{now-86400},1,10,{R2}\n"
  f"{now-7200},1,20,{R2}\n{now-3600},1,,{R2}\n")
PY
printf '#!/bin/sh\ncat %s/prs.json\n' "$T" >"$T/gh"; chmod +x "$T/gh"

O=$(run)
check "claude3: median 20, max 30, sources named" \
  "$(has "$O" "- claude3: 2 cards done, median 20 min, max 30 min (active time, run start)")"
check "claude4: 1 card" \
  "$(has "$O" "- claude4: 1 cards done, median 20 min, max 20 min (run start)")"
check "old PR not counted" "$([ "$(grep -c 'cards done' <<<"$O")" = 2 ] && echo ok || echo no)"
check "review: 3 PRs, median 20, max 60" \
  "$(has "$O" "- review: 3 PRs, median 20 min open to merge, max 60 min")"
check "slowest line: card and PR labelled" \
  "$(has "$O" "  - card #1 (PR 201) claude3 60 min")"
D1=$(date -u -d @$((NOW-4*86400)) +%F)
check "usage period 1 ends at its reset" \
  "$(has "$O" "- weekly usage: 86% -> 76% (period reset on $D1)")"
D2=$(date -u -d @$((NOW+3*86400)) +%F)
check "usage period 2 is separate" \
  "$(has "$O" "- weekly usage: 10% -> 20% (period reset on $D2)")"
check "no usage line crosses a reset" \
  "$(has "$O" "86% -> 20%" | sed 's/ok/no/;t;s/no/ok/')"
check "last line is the TODO" \
  "$([ "$(tail -n1 <<<"$O")" = "One change to try: TODO" ] && echo ok || echo no)"
check "no table (phone: '- ' lines)" "$(has "$O" "|" | sed 's/ok/no/;t;s/no/ok/')"

O=$(run NOTE_PRS_CMD=false)
check "gh fails -> no data line" "$(has "$O" "- no data: merged PRs")"
O=$(run NOTE_PRS_CMD=true)
check "gh bad json -> no data line" "$(has "$O" "- no data: merged PRs")"
rm -rf "$T/st/routes"
O=$(run); rc=$?
check "no routes files -> no minutes data" \
  "$(has "$O" "cards done, no minutes data")"
check "no routes files -> exit 0" "$([ $rc = 0 ] && echo ok || echo no)"
rm -rf "$T/st"
O=$(run); rc=$?
check "no state dir -> no data, exit 0" \
  "$([ $rc = 0 ] && has "$O" "no data: weekly usage" || echo no)"
check "nothing posted (no write calls)" \
  "$(grep -Eq 'gh (pr|issue) (comment|merge|create|edit)|--body' "$S" && echo no || echo ok)"
[ $fails = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
