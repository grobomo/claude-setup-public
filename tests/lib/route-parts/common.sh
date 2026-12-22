# shellcheck shell=bash
# #2187: helpers and variables several parts share, so ROUTE_TEST_ONLY=partN
# runs one part alone. Sourced by test_route_cards_to_workers.sh.
# shellcheck disable=SC2016,SC2034,SC2154
HB=$T/state/router-heartbeat.json
hb() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); v=d["workers"]["claude2"]
print(v["state"], ",".join(map(str, v.get("cards", []))))' "$HB"; }
SS=$T/state/starved-seen.json
WL=$T/state/claude-work.log
P0F=$STATE_DIR/P0; rm -rf "$STATE_DIR/P0-release" "$P0F"
p0() { printf '{"card":%s,"old":1,"who":"u","when":%s}' "$1" "${2:-$(date +%s)}" >"$P0F"; }
lab() { echo "$W,\"p0-of-$1\""; }
W5="claude2 claude3 claude4 claude5 claude6"
two() { ROUTE_WORKERS="claude2 claude3" r; }
PP=$STATE_DIR/P0-pending; SL=$T/sec.log
fx() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select n,noted,head from fixes")))' "$T/routes.db"; }
PA=$STATE_DIR/P0-alert; SL=$T/sec.log
pr5() { # STATE HEAD FIX
  printf '[{"number":12,"state":"%s","url":"u12","head":"%s","fix":"%s"}]' \
    "$1" "$2" "$3" >"$T/prs/5"; }
fx() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select n,noted,head from fixes")))' "$T/routes.db"; }
review() { # FIX [HEAD]: route card 5 into review on PR u12
  reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
  rm -rf "$T/proc/45"; pr5 OPEN "${2:-h1}" "$1"; r; : >"$T/log"; }
ended() { rm -rf "$T/proc/45"; r; : >"$T/log"; } # fix run ends, PR open
nfail() { python3 -I -c 'import sqlite3,sys
print(sqlite3.connect(sys.argv[1]).execute("select count(*) from fails").fetchone()[0])' "$T/routes.db"; }
BL='"worker-ok","blocked"'
write_final_start() {  # the start fake from section C on (#556 split runs)
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $*" >>"$RT/log"
[ -e "$RT/start-fails" ] && exit 1
if [ "$2" = --split ]; then  # #556: split run, own key
  [ -e "$RT/split-start-fails" ] && exit 1
  mkproc "7$3" 888 "7$3" bash /x/as-worker "$1" "route-split-$3"; echo "7$3 888"; exit 0; fi
[ -e "$RT/fail-$2" ] && exit 2
mkproc "4$2" 777 "4$2" bash /x/as-claude2 "route-$2"; echo "4$2 777"
EOF
}
SF=$STATE_DIR/flags.jsonl
