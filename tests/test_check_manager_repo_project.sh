#!/usr/bin/env bash
# Tests #1711: tools/check-manager-repo-project (fixtures, no network).
cd "$(dirname "$0")/.." || exit 1
T=tools/check-manager-repo-project
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fx() { # fx FILE OPTION...
  f=$1; shift; o=""
  for n in "$@"; do o="$o{\"name\":\"$n\"},"; done
  printf '{"data":{"repository":{"projectsV2":{"nodes":[{"number":3,"title":"m","field":{"options":[%s]}}]}}}}' "${o%,}" >"$f"
}
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got $3, want $2)"; fail=1; fi; }
fx "$D/all" Queued Now Verify "Waiting on user" Done Extra
out=$("$T" --fixture "$D/all"); ck "all 5 pass" 0 $?
fx "$D/nov" Queued Now "Waiting on user" Done
out=$("$T" --fixture "$D/nov"); ck "missing Verify fails" 1 $?
case $out in *"missing"*Verify*) ck "names Verify" 1 1;; *) ck "names Verify" 0 1;; esac
case $out in *Queued*) ck "does not blame Queued" 0 1;; *) ck "does not blame Queued" 0 0;; esac
echo '{"data":{}}' >"$D/bad"; "$T" --fixture "$D/bad" >/dev/null; ck "bad input exits 2" 2 $?
"$T" --fixture "$D/none" >/dev/null; ck "missing file exits 2" 2 $?
exit $fail
