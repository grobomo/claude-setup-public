#!/bin/bash
# #1975: check-claims raises one pain signal on a refusal, none on allow.
# C= overrides the tool (mutation checks). Fakes only, no model.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
C=${C:-$D/tools/check-claims}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1 ($OUT)"; F=$((F+1)); fi; }
printf '#!/bin/bash\necho "$@" >>%s/pain.log\n' "$T" >"$T/pain"
printf '#!/bin/bash\nexit 1\n' >"$T/painfail"
printf '#!/bin/bash\necho "{\\"claims\\":[]}"\n' >"$T/model"
chmod +x "$T"/*
export CHECK_CLAIMS_MODEL=$T/model CHECK_CLAIMS_STATE=$T/state
unset CHECK_CLAIMS_ACTIVE
echo "All done." >"$T/ok.txt"
printf 'x\n' >"$T/bad.txt"
run() { OUT=$(PAIN_CMD=${PC:-$T/pain} "$C" "$1" 2>&1); RC=$?; }
# failing fixture: model lists no claims -> allow; use a missing evidence
cat >"$T/model" <<'Y'
#!/bin/bash
cat >/dev/null
echo '{"claims":[{"claim":"it is fixed","quote":"it is fixed","evidence":null}]}'
Y
echo "it is fixed" >"$T/bad.txt"
: >"$T/pain.log"; run "$T/bad.txt"
chk "refused: exit 1" '[ $RC = 1 ]'
chk "refused: one pain call" '[ "$(wc -l <$T/pain.log)" = 1 ]'
chk "kind and source from the catalog" 'grep -q -- "--kind bad_post --source rca.0016" $T/pain.log'
PC=$T/painfail run "$T/bad.txt"
chk "pain failure: exit still 1" '[ $RC = 1 ]'
PC=$T/nonexistent run "$T/bad.txt"
chk "pain missing: exit still 1" '[ $RC = 1 ]'
printf '#!/bin/bash\ncat >/dev/null\necho "{\\"claims\\":[]}"\n' >"$T/model"
: >"$T/pain.log"; run "$T/ok.txt"
chk "no claims: exit 0, nothing raised" '[ $RC = 0 ] && [ ! -s $T/pain.log ]'
echo "$P passed, $F failed"; [ $F = 0 ]
