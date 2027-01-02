#!/bin/sh
# #1823: files whose secretary say text is fixed machine text must post
# with the service voice (--as "L4 service"), or the claim gate refuses
# them (#1607). Static check of the call lines. MUTATE_DIR: dir to read.
# #5213: the list is not by hand: every tool a clock job runs that
# calls say must name a voice (--as), unless listed in the allow file
# below with a reason. A hand list missed post-p0-card-events.
D=${MUTATE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
A="$D/tests/machine-posters-voice.allow"
fail=0
for f in tools/post-major-digest tools/approval-queue tools/finish-deploy-requests tools/post-p0-card-events; do
  # every line that calls say (not --as claude, not a comment) needs the voice
  bad=$(grep -nE '(secretary"?\)?|SECRETARY),? *"say"|SECRETARY, "say"' "$D/$f" \
        | grep -v 'L4 service' | grep -v -- '"--as", "claude"')
  if [ -n "$bad" ]; then echo "FAIL $f: say without service voice: $bad"; fail=1; fi
  grep -q 'L4 service' "$D/$f" || { echo "FAIL $f: no service voice"; fail=1; }
done
n=0
for f in $(cd "$D" && grep -rhoE 'tools/[a-z0-9_-]+' modules/clock/*.d | sort -u); do
  [ -f "$D/$f" ] || continue
  grep -qE '"say"|secretary"? say' "$D/$f" || continue
  n=$((n+1))
  grep -q "^$f " "$A" 2>/dev/null && continue
  grep -qE -- '--as' "$D/$f" || { echo "FAIL $f: a clock job runs it, it calls secretary say, it names no voice (--as); add one or a line in $A"; fail=1; }
done
[ "$n" -ge 5 ] || { echo "FAIL discovery found only $n clock posters"; fail=1; }
[ $fail -eq 0 ] && echo "ok: machine posters use the service voice ($n clock posters found)"
exit $fail
