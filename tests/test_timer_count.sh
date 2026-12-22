#!/bin/bash
# X2 (#1828): the number of "keep" timers is at most 12, and every
# timer is marked. Fixtures only, plus a read-only real listing.
# shellcheck disable=SC2016,SC2317
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=${INV:-$D/tools/inventory-timers}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
mkdir -p "$T/m/a"
: >"$T/marks"
for i in 1 2 3 4 5 6 7 8 9 10; do
  : >"$T/m/a/k$i.timer"; printf 'k%s.timer\tkeep\trole%s\n' "$i" "$i" >>"$T/marks"
done
: >"$T/m/a/old.timer"; printf 'old.timer\tretire\tr\n' >>"$T/marks"
inv() { "$I" --dir "$T/m" --marks "$T/marks" "$@"; }
t "count is 10 keep" '[ "$(inv --count)" = 10 ]'
t "strict passes when all marked" 'inv --strict >/dev/null 2>&1'
t "plan lists only the retired one" '[ "$(inv --plan)" = "systemctl --user disable --now old.timer" ]'
t "each fixture timer has an owner" '! inv 2>/dev/null | awk -F"\t" "\$3==\"-\"" | grep -q .'
: >"$T/m/a/new.timer"
t "unmarked timer fails strict" '! inv --strict >/dev/null 2>&1'
t "unmarked timer shown" 'inv 2>/dev/null | grep -q "^new.timer.UNMARKED"'
for i in 11 12 13; do
  : >"$T/m/a/k$i.timer"; printf 'k%s.timer\tkeep\trole%s\n' "$i" "$i" >>"$T/marks"
done
t "13 keep is over the limit" '[ "$(inv --count)" -gt 12 ]'
# Ratchet on the real tree (#1986): X2 limit 12 reached; it must not grow.
t "real tree keeps at most 12 timers" '[ "$("$I" --count)" -le 12 ]'
t "clean-own-tmp is folded and in the plan" '"$I" --plan | grep -qx "systemctl --user disable --now clean-own-tmp.timer"'
t "real tree: every timer is marked" '"$I" --strict >/dev/null 2>&1'
t "real tree: folded hosts still have OnFailure=" 'for u in modules/monitoring/ssh-login-alert/login-alerts modules/monitoring/security-checks/security-checks modules/monitoring/cleanups/cleanups modules/claude/weekly-report/weekly-report; do grep -q "^OnFailure=" "$D/$u.service" || exit 1; done'
t "real listing runs" '"$I" >/dev/null 2>&1'
exit $fail
