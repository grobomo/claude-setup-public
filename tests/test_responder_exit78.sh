#!/bin/bash
# #2213: responder.py exits 78 with "responder:" on stderr when its
# shellcheck disable=SC2034  # err is read inside eval strings
# config (hub token) is missing; the drop-in stops the restart loop;
# systemd-analyze verify prints nothing (lesson 1918).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
DROPIN=${DROPIN:-$D/modules/pain/pain-responder-config-exit.conf}
R=${RESPONDER:-$D/modules/pain/responder.py}
err=$(env -u HUB_AGENT_TOKEN HUB_TOKEN_FILE="$T/none" python3 -I "$R" --once 2>&1 >/dev/null); rc=$?
ok "missing token exits 78 (rc=$rc)" '[ $rc = 78 ]'
ok "stderr says responder:" 'case $err in responder:*) true;; *) false;; esac'
if command -v systemd-analyze >/dev/null; then
  mkdir -p "$T/u/pain-responder.service.d"
  cp "$D/modules/pain/pain-responder.service.draft" "$T/u/pain-responder.service"
  cp "$DROPIN" "$T/u/pain-responder.service.d/10.conf"
  out=$(cd "$T/u" && systemd-analyze verify ./pain-responder.service 2>&1 | grep 'pain-responder')
  # (verify also warns on host units, e.g. xfs_scrub_all)
  ok "verify output empty ($out)" '[ -z "$out" ]'
fi
ok "drop-in has the line" 'grep -qx "RestartPreventExitStatus=78" "$DROPIN"'
if [ $fails = 0 ]; then echo "PASS: test_responder_exit78"; else echo "FAILED: $fails"; exit 1; fi
