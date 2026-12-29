#!/bin/bash
# #1975: check-no-long-claude raises one pain signal when it exits 1.
# C= overrides the tool (mutation checks). Fakes only.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
C=${C:-$D/tools/check-no-long-claude}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
printf '#!/bin/bash\necho "$@" >>%s/pain.log\n' "$T" >"$T/pain"
printf '#!/bin/bash\nexit 1\n' >"$T/painfail"
cat >"$T/ps" <<'Y'
#!/bin/bash
echo "  101 9000 claude"
echo "  102 60 claude"
echo "  103 99999 bash"
Y
cat >"$T/psnone" <<'Y'
#!/bin/bash
echo "  102 60 claude"
Y
chmod +x "$T"/*
run() { PATH=$T/bin:$PATH; OUT=$(PAIN_RAISE=1 PAIN_CMD=$T/pain "$C" 2>&1); RC=$?; }
mkdir "$T/bin"
cp "$T/ps" "$T/bin/ps"; : >"$T/pain.log"
run
chk "long claude: exit 1" '[ $RC = 1 ]'
chk "long claude: one pain call" '[ "$(wc -l <$T/pain.log)" = 1 ]'
chk "kind and source from the catalog" 'grep -q -- "--kind session_overrun --source rca.0033" $T/pain.log'
chk "call matches hand-written catalog signal" 'python3 -I -c "import json,sys;s=json.load(open(sys.argv[1]))[\"rcas\"][\"0033\"][\"signal\"];a=open(sys.argv[2]).read();sys.exit(0 if \"--kind %s --source %s \"%(s[\"kind\"],s[\"source\"]) in a else 1)" $D/tests/pain/rca-signals.json $T/pain.log'
chk "not the PR-age signal rca.0029" '! grep -q rca.0029 $T/pain.log'
chk "stdout keeps pid line" 'echo "$OUT" | grep -q "pid=101 age=150m"'
OUT=$(PAIN_RAISE=1 PAIN_CMD=$T/painfail "$C" 2>&1); RC=$?
chk "pain failure: exit still 1" '[ $RC = 1 ]'
cp "$T/ps" "$T/bin/ps"; : >"$T/pain.log"
PATH=$T/bin:$PATH
OUT=$(env -u PAIN_RAISE PAIN_CMD="$T/pain" "$C" 2>&1); RC=$?
chk "no PAIN_RAISE: exit 1, pid line, no pain call" '[ $RC = 1 ] && echo "$OUT" | grep -q "pid=101 age=150m" && [ ! -s $T/pain.log ]'
OUT=$(PAIN_RAISE=0 PAIN_CMD="$T/pain" "$C" 2>&1); RC=$?
chk "PAIN_RAISE=0: exit 1, no pain call" '[ $RC = 1 ] && [ ! -s $T/pain.log ]'
cp "$T/psnone" "$T/bin/ps"; : >"$T/pain.log"
run
chk "no long claude: exit 0, nothing raised" '[ $RC = 0 ] && [ ! -s $T/pain.log ]'
echo "$P passed, $F failed"; [ $F = 0 ]
