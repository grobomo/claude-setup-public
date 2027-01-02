#!/usr/bin/env bash
# #3518: wiki/howto/assisted-console-run.md keeps its shape: an Index
# line, 16 numbered steps in run order, each with one command block
# (<= 38 columns), a Check: and an Undo: line; a step that needs root
# or a real credential says "Needs a gsu run (the user)" and names its
# gsu steps file, never the manager (decision 0294); every
# --flag in a block exists in the script it names; an Open part; the
# steps 4, 6, 7, 11 have Send:, a quote block and Where: (#3708); the
# the step 16 Undo names the survey and change step numbers (#3784); the
# module README links the page. PAGE overrides the page (mutations).
# Usage: bash tests/test_assisted_console_run_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
M=$D/modules/console-runner
PAGE_DEFAULT=$D/wiki/howto/assisted-console-run.md
fails=0
# a root step names its gsu steps file and is run by the user (decision 0294)
GSU='^Needs a gsu run \(the user\): `wiki/queue/[A-Za-z0-9._-]+\.steps`'
# shellcheck disable=SC2016
FENCE='/^```$/,/^```$/p'
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

T=$(mktemp -d); dir=$(mktemp -d)
trap 'rm -rf "$dir" "$T"' EXIT

# check_page FILE: print FAIL lines, return 1 on any
check_page() {
  local f=$1 rc=0 n=0 step
  grep -q '^<!-- Index: ' "$f" || { echo "FAIL no Index line"; rc=1; }
  grep -q '^## Open' "$f" || { echo "FAIL no Open part"; rc=1; }
  # steps: split on "### N. " headings, stop at "## Open"
  rm -rf "${dir:?}"/*
  awk -v d="$dir" '
    /^## Open/ {cur=""}
    /^### [0-9]+\. / {n++; cur=sprintf("%s/s%02d", d, n)}
    cur != "" {print > cur}' "$f"
  for step in "$dir"/s*; do
    [ -f "$step" ] || continue
    n=$((n + 1))
    grep -q '^```$' "$step" || { echo "FAIL step $n: no command block"; rc=1; }
    grep -q '^Check: ' "$step" || { echo "FAIL step $n: no Check: line"; rc=1; }
    grep -q '^Undo: ' "$step" || { echo "FAIL step $n: no Undo: line"; rc=1; }
    local long
    long=$(awk '/^```$/ {b=!b; next} b && length($0) > 38 {print length($0)": "$0}' "$step")
    [ -z "$long" ] || { echo "FAIL step $n: line over 38 columns: $long"; rc=1; }
    # steps 4, 6, 7 tell what to send the customer and where (#3708)
    case $(basename "$step") in s04|s06|s07|s11)
      grep -q '^Send: ' "$step" || { echo "FAIL step $n: no Send: line"; rc=1; }
      grep -q '^> ' "$step" || { echo "FAIL step $n: no quote block"; rc=1; }
      grep -q '^Where: .*private setup issue.*never the public repo' "$step" ||
        { echo "FAIL step $n: no Where: line naming the private setup issue"; rc=1; }
      ;; esac
    # step 11 sends both export hashes and the undo page (#3814)
    if [ "$(basename "$step")" = s11 ]; then
      grep -q '^> .*export ok .*export ok ' "$step" ||
        { echo "FAIL step 11: quote lacks both 'export ok SHA256' values"; rc=1; }
      grep -q '^> .*customer-undo-assisted-session.md' "$step" ||
        { echo "FAIL step 11: quote lacks customer-undo-assisted-session.md"; rc=1; }
      for fl in '<export-check-link>' '<undo-link>'; do
        grep '^> ' "$step" | grep -qF -- "$fl" ||
          { echo "FAIL step 11: quote lacks $fl"; rc=1; }
      done
      grep -q '^Links: .*customer-setup-issue.md' "$step" ||
        { echo "FAIL step 11: no Links: line naming customer-setup-issue.md"; rc=1; }
    fi
    # root / credential steps
    if grep -qE 'start-console-session\.sh|credential_intake\.py|^sh install-console-runner\.sh$' "$step" &&
       ! grep -qE "$GSU" "$step"; then
      echo "FAIL step $n: needs root or a credential but does not name its gsu steps file"; rc=1
    fi
    # an ansible-playbook step needs the key and the inventory (#3630)
    if grep -q '^ansible-playbook ' "$step" &&
       ! grep -q '^Needs the user (no root, no gsu)' "$step"; then
      echo "FAIL step $n: runs ansible-playbook but lacks 'Needs the user (no root, no gsu)'"; rc=1
    fi
    # steps that read the 0700 session dir need root (#3595)
    if grep -qE '^python3 -I (survey_summary|change_summary|log_sender|export_session|check_run_done)\.py' "$step" &&
       ! grep -qE "$GSU" "$step"; then
      echo "FAIL step $n: reads the session dir but does not name its gsu steps file"; rc=1
    fi
    # flags: each --flag must be named in the script the block runs
    local script flags fl
    case $(sed -n "$FENCE" "$step") in
      *record-consent-acceptance*) script=../../tools/record-consent-acceptance ;;
      *start-console-session.sh\ survey*) script=run_survey.py ;;
      *start-console-session.sh\ change*) script=run_change.py ;;
      *start-console-session.sh\ prune*) script=start-console-session.sh ;;
      *credential_intake.py*) script=credential_intake.py ;;
      *change_summary.py*) script=change_summary.py ;;
      *log_sender.py*) script=log_sender.py ;;
      *export_session.py*) script=export_session.py ;;
      *check_run_done.py*) script=check_run_done.py ;;
      *run_change.py*) script=run_change.py ;;
      *survey_summary.py*) script=survey_summary.py ;;
      *ansible-playbook*) script= ;; # its flags are ansible's
      *install-console-runner.sh*) script=install-console-runner.sh ;;
      *) script= ;;
    esac
    if [ -n "$script" ]; then
      # the step 4 Undo block runs forget-customer-records (#3879): its
      # flags are checked against that tool below, not against $script
      flags=$(awk '/^```$/ {if (b && blk !~ /forget-customer-records/) printf "%s", blk; b=!b; blk=""; next} b {blk=blk $0 "\n"}' "$step" | grep -oE -- '--[a-z][a-z-]*' | sort -u)
      for fl in $flags; do
        grep -qE -- "(${fl}|\"${fl#--}\")" "$M/$script" ||
          { echo "FAIL step $n: $fl is not in $script"; rc=1; }
      done
    fi
  done
  # step 4 records the consent reply; step 10 fetches the syslog copy
  # (#3717): each command line must be there, before log_sender in 10
  grep -q '^tools/record-consent-acceptance ' "$dir/s04" ||
    { echo "FAIL step 4: no record-consent-acceptance line"; rc=1; }
  for fl in --profile --issue --log --from; do
    grep -q -- "^  $fl " "$dir/s04" ||
      { echo "FAIL step 4: record line lacks $fl"; rc=1; }
  done
  grep -q '^[.][.]/vps-builder/fetch-received-log.sh ' "$dir/s10" ||
    { echo "FAIL step 10: no fetch-received-log.sh line"; rc=1; }
  [ "$(grep -n 'fetch-received-log.sh' "$dir/s10" | head -1 | cut -d: -f1)" -lt \
    "$(grep -n 'log_sender.py' "$dir/s10" | head -1 | cut -d: -f1)" ] 2>/dev/null ||
    { echo "FAIL step 10: fetch is not before log_sender.py"; rc=1; }
  # #3732: the fetch output path and the --received path are one string
  fo=$(awk '/fetch-received-log.sh/{f=1} f && /received.log$/{print $1; exit}' "$dir/s10" 2>/dev/null)
  ro=$(sed -n 's/^  --received //p' "$dir/s10" 2>/dev/null | head -1)
  { [ -n "$fo" ] && [ "$fo" = "$ro" ]; } ||
    { echo "FAIL step 10: fetch output '$fo' is not the --received path '$ro'"; rc=1; }
  # #3732: step 15 names consent-profiles/ and the NAME of step 5
  pn=$(sed -n 's/^  --profile \([a-z-]*\) .*/\1/p' "$dir/s05" 2>/dev/null | head -1)
  { [ -n "$pn" ] && grep -q "consent-profiles/NAME.json" "$dir/s15" 2>/dev/null &&
    grep -q -- "\`$pn\`" "$dir/s15"; } ||
    { echo "FAIL step 15: does not name consent-profiles/NAME.json and step 5's NAME"; rc=1; }
  # #4858: the survey deletes the credential at stop, so step 8 says
  # to take a fresh one and its steps file runs intake before change
  grep -q '^Before: take a fresh credential' "$dir/s08" 2>/dev/null ||
    { echo "FAIL step 8: no 'Before: take a fresh credential' line"; rc=1; }
  sf8=$(sed -n 's/^Needs a gsu run (the user): `\(wiki\/queue\/[^`]*\)`.*/\1/p' "$dir/s08" 2>/dev/null | head -1)
  in8=$(grep -n 'gsu-console-step.sh intake$' "$D/$sf8" 2>/dev/null | head -1 | cut -d: -f1)
  ch8=$(grep -n 'gsu-console-step.sh change$' "$D/$sf8" 2>/dev/null | head -1 | cut -d: -f1)
  { [ -n "$in8" ] && [ -n "$ch8" ] && [ "$in8" -lt "$ch8" ]; } ||
    { echo "FAIL step 8: steps file '$sf8' lacks intake before change"; rc=1; }
  # #3720: step 15 names the clock job that runs the prune daily
  grep -q 'modules/clock/jobs.d/console-runner-prune' "$dir/s15" 2>/dev/null ||
    { echo "FAIL step 15: does not name the console-runner-prune clock job"; rc=1; }
  [ -f "$D/modules/clock/jobs.d/console-runner-prune" ] ||
    { echo "FAIL console-runner-prune clock job is missing"; rc=1; }
  # #3784: the step 16 Undo line names the survey and change steps
  # (computed from the blocks) and no other step number
  local want got sf
  want=$(for sf in "$dir"/s*; do
    sed -n "$FENCE" "$sf" | grep -qE 'start-console-session\.sh (survey|change)' &&
      echo $((10#$(basename "$sf" | tr -d 's')))
  done | sort -n | tr '\n' ' ')
  got=$(grep '^Undo: ' "$dir/s16" 2>/dev/null | grep -oE '[0-9]+' | sort -nu | tr '\n' ' ')
  { [ -n "$want" ] && [ "$want" = "$got" ]; } ||
    { echo "FAIL step 16: Undo names steps '$got', survey and change are '$want'"; rc=1; }
  # #3939: step 14 is the exit check: all five flags, and its --recap
  # path is the file the step 13 real run tees the recap into
  for fl in --survey --change --recap --credential --received; do
    grep -q -- "^  $fl " "$dir/s14" 2>/dev/null ||
      { echo "FAIL step 14: check_run_done block lacks $fl"; rc=1; }
  done
  grep -q '^python3 -I check_run_done.py' "$dir/s14" 2>/dev/null ||
    { echo "FAIL step 14: no check_run_done.py line"; rc=1; }
  local rp
  rp=$(sed -n 's/^  --recap \(.*\) .*/\1/p' "$dir/s14" 2>/dev/null | head -1)
  { [ -n "$rp" ] && grep -qF -- "| tee $rp" "$dir/s13" 2>/dev/null; } ||
    { echo "FAIL step 13: real run does not tee the recap into '$rp'"; rc=1; }
  # #4548: a deploy_user pass as root comes before the first full
  # site.yml line, and both full runs set -e ansible_user
  local tl fl1 pl
  tl=$(grep -n -- '--tags deploy_user' "$dir/s13" 2>/dev/null | head -1 | cut -d: -f1)
  fl1=$(grep -n '^  site.yml' "$dir/s13" 2>/dev/null | grep -v -- '--tags' | head -1 | cut -d: -f1)
  { [ -n "$tl" ] && [ -n "$fl1" ] && [ "$tl" -lt "$fl1" ]; } ||
    { echo "FAIL step 13: no --tags deploy_user line before the first full site.yml line"; rc=1; }
  # each full run (a site.yml line with no --tags) is followed by -e ansible_user
  pl=$(awk '/^```$/ {b=!b; next} b {print}' "$dir/s13" 2>/dev/null | sed 's/ *[\\]$//' |
    awk '/^ansible-playbook/ {if (cur != "") print cur; cur=$0; next} {cur=cur " " $0} END {if (cur != "") print cur}' |
    grep -v -- '--tags' | grep -c -- '-e ansible_user=')
  [ "$pl" = 2 ] ||
    { echo "FAIL step 13: $pl of the 2 full runs set -e ansible_user"; rc=1; }
  # #1199: steps 5 and 8 sign in with the step 3 file; step 14 checks
  # that same path
  local cp
  for sf in s05 s08; do
    for fl in --credential --sign-in-user; do
      grep -q -- "^  $fl " "$dir/$sf" 2>/dev/null ||
        { echo "FAIL step ${sf#s0}: block lacks $fl"; rc=1; }
    done
  done
  cp=$(sed -n 's/^  --credential \(.*\) .*/\1/p' "$dir/s05" 2>/dev/null | head -1)
  { [ -n "$cp" ] && grep -qF -- "--path $cp" "$dir/s03" 2>/dev/null; } ||
    { echo "FAIL step 5: --credential '$cp' is not the step 3 --path"; rc=1; }
  [ "$n" -eq 16 ] || { echo "FAIL expected 16 steps, found $n"; rc=1; }
  return $rc
}

out=$(check_page "${PAGE:-$PAGE_DEFAULT}"); rc=$?
[ -z "$out" ] || echo "$out"
if [ $rc = 0 ]; then ok "page shape"; else bad "page shape"; fi

PAGE_USED=${PAGE:-$PAGE_DEFAULT}
if grep -q 'howto/assisted-console-run.md' "${README:-$M/README.md}"; then
  ok "README links the page"; else bad "README links the page"; fi

# the order of the 16 commands
order=$(awk '
  /^### [0-9]+\. /{blk=""; inb=0; n++}
  /^```$/ {inb=!inb; if (!inb) print n": "blk; next}
  inb {blk=blk" "$0}' "$PAGE_USED" | sed 's/ *[\\]//g' | tr -s ' ')
i=0
exp=("install-console-runner.sh --dry-run" "sh install-console-runner.sh" "credential_intake.py intake" "render-consent" "start-console-session.sh survey" "survey_summary.py" "run_change.py --print-line" "start-console-session.sh change" "change_summary.py" "log_sender.py check" "export_session.py" "credential_intake.py delete" "ansible-playbook -i <inventory> site.yml --tags deploy_user --check --diff" "check_run_done.py" "start-console-session.sh prune" "start-console-session.sh stop")
for e in "${exp[@]}"; do
  i=$((i + 1))
  echo "$order" | grep -E "^$i: " | grep -qF -- "$e" ||
    { bad "step $i runs: $e"; continue; }
done
[ "$fails" = 0 ] && ok "run order"

# negative cases: copies of the page that must fail
if [ -z "${PAGE:-}" ]; then
  neg() { # name sed-expr
    sed "$2" "$PAGE_DEFAULT" > "$T/p.md"
    if check_page "$T/p.md" >/dev/null; then bad "mutant passes: $1"
    else ok "mutant fails: $1"; fi
  }
  neg "one step without Undo:" '0,/^Undo: /s/^Undo: /Redo: /'
  neg "39-column command line" '0,/^CR_ROOT=/s/$/                                   /'
  neg "no step 14" '/^### 14\./,/^## Open/{/^## Open/!d}'
  neg "no step 13" '/^### 13\./,/^### 14\./{/^### 14\./!d}'
  neg "export step without Needs line" '/^### 11\./,/^### 12\./s/^Needs a gsu run (the user)/Needs a person/'
  neg "no vps-builder step" '/^### 13\./,/^### 14\./{/^### 14\./!d}'
  neg "vps-builder step without Needs line" '/^### 13\./,/^### 14\./s/^Needs the user (no root/Needs a person (no root/'
  neg "no change summary step" '/^### 9\./,/^### 10\./{/^### 10\./!d}'
  neg "no Needs line on survey summary" '/^### 6\./,/^### 7\./s/^Needs a gsu run (the user)/Needs a person/'
  neg "no Send: line in step 6" '/^### 6\./,/^### 7\./s/^Send: /Note: /'
  neg "no Send: line in step 11" '/^### 11\./,/^### 12\./s/^Send: /Note: /'
  neg "step 11 quote without the undo page" '/^### 11\./,/^### 12\./s/customer-undo-assisted-session.md/x.md/'
  neg "step 11 quote without <export-check-link>" '/^### 11\./,/^### 12\./s/<export-check-link>/the page/'
  neg "step 11 quote without <undo-link>" '/^### 11\./,/^### 12\./s/<undo-link>/the page/'
  neg "step 11 without the Links: line" '/^### 11\./,/^### 12\./s/^Links: /Note: /'
  neg "no quote block in step 4" '/^### 4\./,/^### 5\./s/^> /  /'
  neg "no Where: line in step 7" '/^### 7\./,/^### 8\./s/^Where: /Note: /'
  neg "step 10 without the fetch line" '/^\.\.\/vps-builder\/fetch-received-log.sh /,/^  <dir>\/received.log/d'
  neg "step 4 without the record line" '/^tools\/record-consent-acceptance /,/^  --from /d'
  neg "step 4 records a typed --line, not --from" '/^### 4\./,/^### 5\./s/^  --from <customer-login>/  --line x/'
  neg "step 5 without --sign-in-user" '/^### 5\./,/^### 6\./{/--sign-in-user/d}'
  neg "step 8 without --credential" '/^### 8\./,/^### 9\./{/--credential/d}'
  neg "step 14 without the clock job" 's#modules/clock/jobs.d/console-runner-prune#modules/clock/jobs.d/x#g'
  neg "--received placeholder renamed" 's#--received <dir>/received.log#--received <copy>#'
  neg "step 14 without consent-profiles" 's#consent-profiles/NAME#profiles/NAME#'
  neg "prune flag the script lacks" 's/--dry-run --profile/--dry-run --bogus-flag/'
  neg "flag the script lacks" 's/--dry-run/--bogus-flag/'
  neg "step 16 Undo names steps 6 and 10" '/^### 16\./,/^## Open/s/(steps 5 and 8 give/(steps 6 and 10 give/'
  neg "no check_run_done step" '/^### 14\./,/^### 15\./{/^### 15\./!d}'
  neg "check_run_done flag the script lacks" 's/--credential <tmpfs/--bogus-flag <tmpfs/'
  neg "check_run_done without --received" '/^python3 -I check_run_done/,/^```$/{/--received/d}'
  neg "check_run_done step without Needs line" '/^### 14\./,/^### 15\./s/^Needs a gsu run (the user)/Needs a person/'
  neg "check_run_done step without Undo" '/^### 14\./,/^### 15\./s/^Undo: /Redo: /'
  neg "step 13 recap not kept in the --recap file" 's#  . tee <dir>/recap.txt#  >/dev/null#'
  neg "step 13 without the deploy_user pass" '/^### 13\./,/^### 14\./{/--tags deploy_user/d}'
  neg "step 13 real run without -e ansible_user" '/^### 13\./,/^### 14\./s/^  site.yml -e ansible_user=deploy .*/  site.yml \\/'
  neg "step 13 dry run without -e ansible_user" '/^### 13\./,/^### 14\./{/^  site.yml --check --diff/{N;s/\n.*//}}'
  neg "no Needs line on a root step" '/^### 2\./,/^### 3\./s/^Needs a gsu run (the user)/Needs a person/'
fi
echo "failures: $fails"
[ "$fails" = 0 ]
