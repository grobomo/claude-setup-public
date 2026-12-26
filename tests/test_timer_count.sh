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
# Heredoc timers (#2546): an installer that writes $N.timer counts too.
mkdir -p "$T/m/b"
printf '#!/bin/bash\nN=foo\ncat > "$UD/$N.timer" <<EOF\n[Timer]\nEOF\n' >"$T/m/b/install-foo.sh"
rm -f "$T/m/a/new.timer" "$T/m/a/k11.timer" "$T/m/a/k12.timer" "$T/m/a/k13.timer"
t "heredoc foo.timer with no row is unmarked" 'inv 2>/dev/null | grep -q "^foo.timer.UNMARKED" && ! inv --strict >/dev/null 2>&1'
printf 'foo.timer\tfold\tclock\n' >>"$T/marks"
t "heredoc foo.timer with a fold row passes" 'inv --strict >/dev/null 2>&1'
t "gsu timers are marked fold" 'grep -qx "claude-watch-gsu-runs.timer.fold.clock" "$D/wiki/inventory/timers.tsv" && grep -qx "claude-sudo-audit-post.timer.fold.clock" "$D/wiki/inventory/timers.tsv"'
# Per host (#2215): VPS keep timers are counted apart.
mkdir -p "$T/h/a"; : >"$T/hm"
for i in $(seq 1 12); do : >"$T/h/a/m$i.timer"; printf 'm%s.timer\tkeep\tr\n' "$i" >>"$T/hm"; done
for i in 1 2; do : >"$T/h/a/v$i.timer"; printf 'v%s.timer\tkeep\tr\tvps\n' "$i" >>"$T/hm"; done
hinv() { "$I" --dir "$T/h" --marks "$T/hm" "$@"; }
t "12 main + 2 vps: --count is 12 (passes the cap)" '[ "$(hinv --count)" -le 12 ] && [ "$(hinv --count)" = 12 ]'
t "12 main + 2 vps: --count-host vps is 2" '[ "$(hinv --count-host vps)" = 2 ]'
t "12 main + 2 vps: --count-host main is 12" '[ "$(hinv --count-host main)" = 12 ]'
: >"$T/h/a/m13.timer"; printf 'm13.timer\tkeep\tr\n' >>"$T/hm"
t "13 main keep fails the cap" '[ "$(hinv --count)" -gt 12 ]'
t "real tree: deadman-check and restore-preflight are keep on vps" '[ "$("$I" --count-host vps)" = 2 ]'
# Ratchet on the real tree (#1986): X2 limit 12 reached; it must not grow.
t "real tree keeps at most 12 timers" '[ "$("$I" --count)" -le 12 ]'
t "clean-own-tmp is marked fold (its unit files are gone, #2545)" 'grep -qx "clean-own-tmp.timer.fold.clock" "$D/wiki/inventory/timers.tsv"'
t "ci-health is marked fold, owner clock (#2586)" 'grep -qx "ci-health.timer.fold.clock" "$D/wiki/inventory/timers.tsv"'
t "real tree: every timer is marked" '"$I" --strict >/dev/null 2>&1'
t "real tree: folded hosts still have OnFailure=" 'for u in modules/monitoring/ssh-login-alert/login-alerts modules/monitoring/security-checks/security-checks modules/monitoring/cleanups/cleanups modules/claude/weekly-report/weekly-report; do grep -q "^OnFailure=" "$D/$u.service" || exit 1; done'
t "real listing runs" '"$I" >/dev/null 2>&1'
exit $fail
