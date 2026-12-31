#!/bin/sh
# #1823: files whose secretary say text is fixed machine text must post
# with the service voice (--as "L4 service"), or the claim gate refuses
# them (#1607). Static check of the call lines. MUTATE_DIR: dir to read.
D=${MUTATE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0
for f in tools/post-major-digest tools/approval-queue tools/finish-deploy-requests tools/post-p0-card-events; do
  # every line that calls say (not --as claude, not a comment) needs the voice
  bad=$(grep -nE '(secretary"?\)?|SECRETARY),? *"say"|SECRETARY, "say"' "$D/$f" \
        | grep -v 'L4 service' | grep -v -- '"--as", "claude"')
  if [ -n "$bad" ]; then echo "FAIL $f: say without service voice: $bad"; fail=1; fi
  grep -q 'L4 service' "$D/$f" || { echo "FAIL $f: no service voice"; fail=1; }
done
[ $fail -eq 0 ] && echo "ok: machine posters use the service voice"
exit $fail
