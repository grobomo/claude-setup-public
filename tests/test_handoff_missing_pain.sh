#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# show-session-facts.sh raises pain (#1991, rca-0009): a fresh start that
# finds the HANDOFF-EXPECTED stamp but no handoff calls PAIN_CMD once with
# the kind, source and fingerprint of tests/pain/rca-signals.json 0009.
# H=path overrides the hook (mutations).
export SESSION_HEADLESS=0
D=$(cd "$(dirname "$0")/.." && pwd)
H=${H:-"$D/modules/claude/continuous-work/show-session-facts.sh"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      pain: $(cat "$T/pain.log")"; F=$((F+1)); fi; }
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\n' >"$T/pain"
chmod +x "$T/pain"
# shellcheck disable=SC2034,SC2016  # out is read by the eval strings in chk
run() { # SOURCE STAMP(1/0) HANDOFF(none|empty|text)
  rm -rf "$T/st"; mkdir -p "$T/st" "$T/p"; : >"$T/pain.log"
  [ "$2" = 1 ] && touch "$T/st/HANDOFF-EXPECTED"
  case "$3" in empty) : >"$T/st/handoff.md";; text) echo "next: x" >"$T/st/handoff.md";; esac
  out=$(printf '{"source":"%s"}' "$1" | env PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' \
    STATE_DIR="$T/st" HANDOFF_FILE="$T/st/handoff.md" HOME="$T" PROJECT_DIR="$T/p" \
    SYSTEMCTL_CMD=true BOARD_CMD='' SECRETARY_CMD='' PAIN_CMD="$T/pain" sh "$H" 2>&1); }
cmp() { python3 -I - "$D" "$T/pain.log" <<'PY'
import json, sys
d, log = sys.argv[1], sys.argv[2]
sys.path.insert(0, d + "/modules/pain")
import fingerprint
sig = json.load(open(d + "/tests/pain/rca-signals.json"))["rcas"]["0009"]["signal"]
calls = [json.loads(l) for l in open(log) if l.strip()]
if len(calls) != 1:
    sys.exit("calls: %d" % len(calls))
a = calls[0]
o = {a[i][2:]: a[i + 1] for i in range(0, len(a) - 1, 2)}
want = fingerprint.fingerprint(sig["source"], sig["kind"], sig["subject"])
got = fingerprint.fingerprint(o.get("source"), o.get("kind"), o.get("subject"))
ok = (o.get("kind") == sig["kind"] and o.get("source") == sig["source"]
      and got == want and o.get("severity") == str(sig["severity"]) and o.get("key"))
sys.exit(0 if ok else "mismatch: %r" % o)
PY
}
run startup 1 none
chk "stamp, no handoff: one pain call matching rca 0009" 'cmp'
chk "stamp cleared after the raise" '[ ! -e "$T/st/HANDOFF-EXPECTED" ]'
chk "hook output does not mention the pain call" '[[ $out != *handoff_missing* ]]'
run startup 1 empty
chk "stamp, empty handoff: one pain call" 'cmp'
run startup 1 text
chk "stamp, handoff present: no pain call" '[ ! -s "$T/pain.log" ]'
chk "handoff still shown" '[[ $out == *"HANDOFF from the previous session"* ]]'
run startup 0 none
chk "no stamp (not a planned restart): no pain call" '[ ! -s "$T/pain.log" ]'
run compact 1 none
chk "compaction: no pain call, stamp kept" '[ ! -s "$T/pain.log" ] && [ -e "$T/st/HANDOFF-EXPECTED" ]'
echo "$P passed, $F failed"; [ "$F" = 0 ]
