#!/bin/bash
# #1629: route-prs --manager lists the owner's open PRs that are not on a
# worker branch (manager RCA/wiki PRs), with CI pending; skips drafts,
# worker branches and other authors.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
case $1 in
  pr) if [ "$2" = view ]; then
        if [ "$3" = 1385 ]; then
          echo '{"state":"OPEN","statusCheckRollup":[{"__typename":"CheckRun","status":"IN_PROGRESS"}]}'
        else
          echo '{"state":"OPEN","statusCheckRollup":[{"__typename":"CheckRun","status":"COMPLETED","conclusion":"SUCCESS"}]}'
        fi
      else cat <<'J'
[{"number":1384,"url":"u/1384","headRefName":"manager/rca-0031","headRefOid":"aaa","isDraft":false,"author":{"login":"me"}},
 {"number":1385,"url":"u/1385","headRefName":"wiki-fix","headRefOid":"bbb","isDraft":false,"author":{"login":"me"}},
 {"number":1386,"url":"u/1386","headRefName":"claude3/12-x","headRefOid":"ccc","isDraft":false,"author":{"login":"me"}},
 {"number":1387,"url":"u/1387","headRefName":"wip","headRefOid":"ddd","isDraft":true,"author":{"login":"me"}},
 {"number":1388,"url":"u/1388","headRefName":"outsider","headRefOid":"eee","isDraft":false,"author":{"login":"other"}}]
J
      fi ;;
esac
EOF2
chmod +x "$T/gh"
out=$(GH=$T/gh BOARD_CONFIG=$T/board.env ROUTE_PRS_CACHE_TTL=0 ROUTE_OWNER=me STATE_DIR=$T "$RP" --manager)
got=$(printf '%s' "$out" | python3 -I -c 'import json,sys
print(" ".join("%s:%s" % (x["number"], x["pending"]) for x in json.load(sys.stdin)))')
if [ "$got" = "1384:False 1385:True" ]; then echo "ok   manager PRs listed, others skipped"
else echo "FAIL got: $got"; exit 1; fi
