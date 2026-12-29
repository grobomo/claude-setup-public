#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-journald-size.sh: journal disk use over a limit.
# Env: SCAN_JOURNAL_CMD (default "journalctl --disk-usage"), SCAN_JOURNAL_MAX_MB (2048)
CHECK=journald-size; . "$(dirname "$0")/lib.sh"
out=$(${SCAN_JOURNAL_CMD:-journalctl --disk-usage} 2>/dev/null) || exit 0
mb=$(echo "$out" | grep -oE '[0-9.]+[KMGT]' | tail -1 | awk '{u=substr($0,length($0));v=substr($0,1,length($0)-1);
  m=(u=="K")?v/1024:(u=="M")?v:(u=="G")?v*1024:v*1048576; printf "%d", m}')
[ -n "$mb" ] || exit 0
[ "$mb" -le "${SCAN_JOURNAL_MAX_MB:-2048}" ] || finding "journal uses $mb MB, limit ${SCAN_JOURNAL_MAX_MB:-2048}"
exit 0
