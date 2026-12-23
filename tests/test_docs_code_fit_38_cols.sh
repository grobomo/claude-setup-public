#!/bin/bash
# #2426: one test for "code lines fit 38 columns" (folds 4 tests,
# part of #1728). Each LIST line: FILE <TAB> MODE
#   code    fenced or 4-space indented lines (rule 9)
#   fenced  fenced lines only
# ROOT overrides the repo root (mutation tests).
LIST='
modules/claude/alarm-agent/README.md	code
modules/claude/gsu-run/README.md	code
modules/claude/install/README.md	code
modules/claude/research/README.md	code
modules/claude/subagent-models/README.md	code
modules/claude/usage/README.md	code
README.md	code
modules/agent-firewall/README.md	code
modules/backup/config-snapshot/README.md	code
modules/comms-app/README.md	code
modules/hardening/logging/README.md	code
modules/l1-support/README.md	code
modules/video-frames/README.md	code
modules/wiki-viewer/README.md	code
modules/vps-builder/README.md	code
modules/vps-builder/roles/vps_deploy_user/README.md	code
wiki/reports/no-cards-causes.md	fenced
wiki/reports/rebuild-phase-3.md	fenced
modules/hardening/ssh/docs/keep-ssh-connections-alive.md	fenced
wiki/howto/ssh-disconnects-and-tmux.md	fenced
wiki/howto/watch-verify.md	fenced
wiki/plans/totp-approval.md	fenced
'
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0 total=0
while IFS=$'\t' read -r F mode; do
  [ -n "$F" ] || continue
  [ -f "$D/$F" ] || { echo "FAIL: no $F"; fail=1; continue; }
  case $mode in
    code)   cond='(c||/^    /)' ;;
    fenced) cond='c' ;;
    *) echo "FAIL: bad mode $mode for $F"; fail=1; continue ;;
  esac
  out=$(awk -v f="$F" "/^ *\`\`\`/{c=!c;next} $cond && length>38{print f\":\"FNR\": \"\$0}" "$D/$F")
  [ -n "$out" ] && { echo "FAIL: code over 38 columns:"; echo "$out"; fail=1; }
  total=$((total+1))
done <<< "$LIST"
[ $fail = 0 ] && echo "ok: code lines fit 38 columns in $total files"
exit $fail
