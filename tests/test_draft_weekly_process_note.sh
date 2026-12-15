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
  REPO=o/r NOTE_PRS_CMD="$T/gh" "$@" python3 -I "$S"; }

mkdir -p "$T/st"
python3 -I - "$T" "$NOW" <<'PY'
import sqlite3, sys, json, time
t, now = sys.argv[1], int(sys.argv[2])
c = sqlite3.connect(t + "/st/routes.db")
c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT,"
          " started INTEGER, pid INTEGER, state TEXT, pr TEXT)")
c.executemany("INSERT INTO routes VALUES(?,?,?,?,?,?)", [
    (1, "claude3", now - 7200, 0, "review", ""),
    (2, "claude3", now - 7200, 0, "review", ""),
    (3, "claude4", now - 7200, 0, "review", "")])
c.commit()
iso = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(s))
b = now - 7200
prs = [
 {"headRefName": "claude3/1-a", "createdAt": iso(b+600),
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
open(t + "/st/usage-limits.csv", "w").write(
  f"{now-9*86400},1,5,x\n{now-6*86400},1,12.5,x\nbad line\n"
  f"{now-86400},1,40,x\n{now-3600},1,,x\n")
PY
printf '#!/bin/sh\ncat %s/prs.json\n' "$T" >"$T/gh"; chmod +x "$T/gh"

O=$(run)
check "claude3: 2 cards, median 20, max 30" \
  "$(has "$O" "- claude3: 2 cards done, median 20 min, max 30 min")"
check "claude4: 1 card" \
  "$(has "$O" "- claude4: 1 cards done, median 20 min, max 20 min")"
check "old PR not counted" "$([ "$(grep -c 'cards done' <<<"$O")" = 2 ] && echo ok || echo no)"
check "review: 3 PRs, median 20, max 60" \
  "$(has "$O" "- review: 3 PRs, median 20 min open to merge, max 60 min")"
check "slowest PR line" "$(has "$O" "  - #1 claude3 60 min")"
check "usage start and end in window" \
  "$(has "$O" "- weekly usage: 12.5% -> 40%")"
check "last line is the TODO" \
  "$([ "$(tail -n1 <<<"$O")" = "One change to try: TODO" ] && echo ok || echo no)"
check "no table (phone: '- ' lines)" "$(has "$O" "|" | sed 's/ok/no/;t;s/no/ok/')"

O=$(run NOTE_PRS_CMD=false)
check "gh fails -> no data line" "$(has "$O" "- no data: merged PRs")"
O=$(run NOTE_PRS_CMD=true)
check "gh bad json -> no data line" "$(has "$O" "- no data: merged PRs")"
echo garbage >"$T/st/routes.db"
O=$(run); rc=$?
check "bad routes.db -> no minutes data" \
  "$(has "$O" "no data: card minutes")"
check "bad routes.db -> exit 0" "$([ $rc = 0 ] && echo ok || echo no)"
rm -rf "$T/st"
O=$(run); rc=$?
check "no state dir -> no data, exit 0" \
  "$([ $rc = 0 ] && has "$O" "no data: weekly usage" || echo no)"
check "nothing posted (no write calls)" \
  "$(grep -Eq 'gh (pr|issue) (comment|merge|create|edit)|--body' "$S" && echo no || echo ok)"
[ $fails = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
