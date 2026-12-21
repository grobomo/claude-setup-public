#!/bin/bash
# tools/check-main-red raises pain (#1974, rca-0019): a red main
# calls PAIN_CMD once with the kind, source and fingerprint of
# tests/pain/rca-signals.json 0019; green raises nothing.
# M=path overrides the tool (mutations).
# shellcheck disable=SC2016  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-"$D/tools/check-main-red"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      pain: $(cat "$T/pain.log")"; F=$((F+1)); fi; }
mkdir -p "$T/bin"
echo "PUBLIC_REPO=o/p" >"$T/board.env"
SHA=$(printf 'b%.0s' $(seq 40))
cat >"$T/bin/gh" <<'G'
#!/bin/bash
case "$2" in
*check-runs*) printf '%s\n%s\n' 0 "$FAIL";;
*commits/main) echo "$SHA Fix x (#7)";;
*) exit 1;;
esac
G
printf '#!/bin/bash\n:\n' >"$T/bin/board"
# Fake pain-raise: one JSON line of its argv per call.
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\n' >"$T/pain"
chmod +x "$T/bin/gh" "$T/bin/board" "$T/pain"
run() { # FAIL
  rm -rf "$T/st"; : >"$T/pain.log"
  env BOARD_CONFIG="$T/board.env" STATE_DIR="$T/st" BOARD_CMD="$T/bin/board" \
    PAIN_CMD="$T/pain" PATH="$T/bin:$PATH" FAIL="$1" SHA="$SHA" \
    bash "$M" >/dev/null 2>&1; }
# Compare the call with the 0019 signal: kind, source, fingerprint.
cmp() { python3 -I - "$D" "$T/pain.log" <<'P'
import json, sys
d, log = sys.argv[1], sys.argv[2]
sys.path.insert(0, d + "/modules/pain")
import fingerprint
sig = json.load(open(d + "/tests/pain/rca-signals.json"))["rcas"]["0019"]["signal"]
calls = [json.loads(l) for l in open(log) if l.strip()]
if len(calls) != 1:
    sys.exit("calls: %d" % len(calls))
a = calls[0]
o = {a[i][2:]: a[i + 1] for i in range(0, len(a) - 1, 2)}
want = fingerprint.fingerprint(sig["source"], sig["kind"], sig["subject"])
got = fingerprint.fingerprint(o.get("source"), o.get("kind"), o.get("subject"))
ok = (o.get("kind") == sig["kind"] and o.get("source") == sig["source"]
      and got == want and o.get("severity") == str(sig["severity"]))
sys.exit(0 if ok else "mismatch: %r" % o)
P
}
run 2
chk "red main: one pain call matching rca 0019" 'cmp'
run 0
chk "green main: no pain call" '[ ! -s "$T/pain.log" ]'
echo "$P passed, $F failed"; [ "$F" = 0 ]
