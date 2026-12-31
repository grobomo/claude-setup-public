#!/bin/bash
# tools/worker-alarm: under a P0, a STUCK PR line of a card outside the
# P0 is one held line, no alert item (dl-f45b72ce, part of #1728).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/worker-alarm-lib.sh"
export ALARM_CARD_LABELS_CMD="echo none"
export MASTER_LOG_CMD=$T/mlog
printf '#!/bin/bash\necho "$@" >>"$0.log"\n' >"$T/mlog"; chmod +x "$T/mlog"
stuck() { reset; hb busy
  sql "INSERT INTO routes VALUES($1,'claude2',$T0,0,'review','14',0,0)" \
      "INSERT INTO fixes VALUES('14',$1,2,1,0,'')"; }
due() { run show; NOW=$((T0+901)); hb busy; }

echo "== non-P0 card, P0 on"
stuck 4; echo '{"card": 9}' >"$STATE_DIR/P0"; due; run show
chk "H1 held line, no STUCK PR" 'has "held by P0: #4 PR 14" && ! has "STUCK PR"'
rm -f "$T/mlog.log"; run
chk "H2 check: exit 0, no alert item" '[ $RC = 0 ] && ! grep -q . "$T/mlog.log" 2>/dev/null'
echo "== P0 card"
stuck 9; echo '{"card": 9}' >"$STATE_DIR/P0"; due; run show
chk "H3 P0 card keeps STUCK PR" 'has "claude2 STUCK PR: #9 14" && ! has "held by P0"'
echo "== no P0 file"
stuck 4; due; run show
chk "H4 STUCK PR returns" 'has "STUCK PR: #4 14" && ! has "held by P0"'
finish
