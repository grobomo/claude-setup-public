#!/bin/bash
# #1091: route-prs finds an open PR older than the newest 100.
# Fake gh honours --state: "all" returns only the 100 newest PRs,
# "open" returns every open PR (like GitHub).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
st=; for a in "$@"; do [ "$p" = --state ] && st=$a; p=$a; done
case $1 in pr) ;; *) exit 0 ;; esac
[ "$2" = view ] && { echo '{"number":674,"mergeable":"MERGEABLE","statusCheckRollup":[]}'; exit 0; }
python3 -I - "$st" <<'PY'
import json, sys
st = sys.argv[1]
old = {"number": 674, "state": "OPEN", "url": "u674", "mergeable": "MERGEABLE",
       "headRefName": "claude3/844-approve-bar-top", "headRefOid": "abc",
       "mergedAt": None, "body": "", "statusCheckRollup": []}
new = [{"number": 1000 + i, "state": "MERGED", "url": "u", "mergedAt": "x",
        "headRefName": "claude9/%d-x" % i, "headRefOid": "d", "body": ""}
       for i in range(100)]
print(json.dumps([old] if st == "open" else new))
PY
EOF2
chmod +x "$T/gh"
out=$(GH=$T/gh BOARD_CONFIG=$T/board.env ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 844)
if echo "$out" | grep -q '"number": 674'; then echo "ok   old open PR found"; else echo "FAIL old open PR missed: $out"; exit 1; fi
