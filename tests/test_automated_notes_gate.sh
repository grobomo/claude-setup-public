#!/bin/bash
# #1901: the notes run-live-checks and run-after-deploy post (pass and
# fail forms) go through the REAL evidence gate (tools/claim_gate.py,
# #1607) and must be allowed. write-qa-notes is covered by
# tests/test_write_qa_notes.py (test_note_passes_evidence_gate, #1652);
# route-cards-to-workers posts only as "L4 router", exempt in the gate.
# S=path overrides run-live-checks, A=path run-after-deploy (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/run-live-checks"}; A=${A:-"$D/tools/run-after-deploy"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; cat "$T/log" "$T/refused" 2>/dev/null; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
export STATE_DIR=$T/state CLAIM_GATE_HOOK=$T/none BREAK_GLASS_FILE=$T/none
L=$T/live; git init -q -b main "$L"; cd "$L" || exit 1
mkdir tests; printf 'exit 0\n' >tests/t_ok.sh; printf 'echo boom; exit 3\n' >tests/t_bad.sh
git add -A; git commit -qm base; OLD=$(git rev-parse HEAD)
git commit -q --allow-empty -m "#21 pass card (#201)"
git commit -q --allow-empty -m "#22 fail card (#202)"
NEW=$(git rev-parse HEAD)
mkdir "$T/b"
printf '## Live check:\n- bash tests/t_ok.sh\n## After deploy:\n- bash tests/t_ok.sh\n' >"$T/b/201"
printf '## Live check:\n- bash tests/t_bad.sh\n## After deploy:\n- bash tests/t_bad.sh\n' >"$T/b/202"
printf '#!/bin/bash\ncat "%s/b/$1"\n' "$T" >"$T/body"
# a say that runs the real gate; logs what it let through
cat >"$T/say" <<X
#!/bin/bash
if python3 -I -c 'import sys; sys.path.insert(0, "$D/tools"); import claim_gate; claim_gate.require(sys.argv[1], "secretary say")' "\$2" 2>>"$T/refused"; then
  printf 'SAY %s :: %s\n' "\$1" "\$2" >>"$T/log"
else exit 2; fi
X
printf '#!/bin/bash\n[ "$1" = list ] && exit 0\nexit 0\n' >"$T/card"
chmod +x "$T/body" "$T/say" "$T/card"
export PR_BODY_CMD=$T/body SAY_CMD=$T/say CARD_CMD=$T/card REPO=o/board PR_REPO=o/code
: >"$T/log"; : >"$T/refused"
"$S" "$OLD" "$NEW" >"$T/out" 2>&1
chk "live check pass note allowed by the gate" 'grep -q "^SAY o/board#21 :: Live check passed" $T/log'
chk "live check fail note allowed by the gate" 'grep -q "^SAY o/board#22 :: Live check FAILED" $T/log'
chk "live check pass note has an Evidence file" 'grep -A3 "^SAY o/board#21" $T/log | grep -q "^Evidence: $STATE_DIR/kept-output/"'
"$A" "$OLD" "$NEW" >"$T/out2" 2>&1
chk "after deploy pass note allowed by the gate" 'grep -q "^SAY o/board#21 :: After deploy passed" $T/log'
chk "after deploy fail note allowed by the gate" 'grep -q "^SAY o/board#22 :: After deploy FAILED" $T/log'
chk "no refusal logged" '! grep -q "refused by the evidence gate" $T/refused'
echo "passed $P, failed $F"; [ $F = 0 ]
