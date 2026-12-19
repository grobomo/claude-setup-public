#!/bin/bash
# Tests install-cloud-leaf-cert.sh (#1359) with a throwaway CA made
# here. No root, no real keys.
S=$(cd "$(dirname "$0")/.." && pwd)/install-cloud-leaf-cert.sh
T=$(mktemp -d /tmp/cloudcert-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 2
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
q() { openssl "$@" >/dev/null 2>&1; }

# throwaway CA and leaves
q req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
  -keyout ca.key -out ca.crt -days 2 -subj /CN=test-ca
leaf() { # NAME [extra x509 args]
  local n=$1; shift
  q req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
    -keyout "$n.key" -out "$n.csr" -subj "/CN=$n"
  q x509 -req -in "$n.csr" -CA ca.crt -CAkey ca.key \
    -out "$n.crt" "$@"
  chmod 600 "$n.key"
}
leaf good -days 1
leaf other -days 1
mkdir -m 700 dest

run() { "$S" "$@" >out 2>&1; }
expect_refused() { # NAME WANT-TEXT ARGS...
  local n=$1 want=$2; shift 2
  if run "$@"; then bad "$n: installed, want refused"
  elif ! grep -q "$want" out; then bad "$n: no '$want' in: $(cat out)"
  elif [ -e dest/leaf.key ]; then bad "$n: key copied anyway"
  else ok "$n refused"; fi
}

chmod 640 good.key
expect_refused "group-readable key" "group/world" good.crt good.key dest
chmod 604 good.key
expect_refused "world-readable key" "group/world" good.crt good.key dest
chmod 600 good.key

ln -s good.key link.key
expect_refused "symlinked key" "symlink" good.crt link.key dest
ln -s good.crt link.crt
expect_refused "symlinked cert" "symlink" link.crt good.key dest

mkdir -p repo/.git
cp good.key repo/k.key
chmod 600 repo/k.key
expect_refused "key in git tree" "git work tree" good.crt repo/k.key dest
mkdir -m 700 repo/d
expect_refused "dest in git tree" "git work tree" good.crt good.key repo/d

expect_refused "wrong key" "does not match" good.crt other.key dest
mkdir -m 755 open
expect_refused "dest mode 755" "mode 700" good.crt good.key open
expect_refused "missing dest" "missing" good.crt good.key nodir

if openssl x509 -help 2>&1 | grep -q not_after; then
  leaf old -not_before 20200101000000Z -not_after 20200102000000Z
  expect_refused "expired cert" "expired" old.crt old.key dest
else
  echo "skip expired cert (openssl has no -not_after)"
fi

if run good.crt good.key dest; then
  if grep -q "subject=.*CN *= *good" out && grep -q notAfter= out \
    && ! grep -q "PRIVATE KEY" out \
    && [ "$(stat -c %a dest/leaf.key)" = 600 ] \
    && cmp -s good.key dest/leaf.key; then
    ok "good cert installed, subject+expiry shown, key not printed"
  else bad "good install output/mode wrong: $(cat out)"; fi
else bad "good cert refused: $(cat out)"; fi

[ $fail -eq 0 ] && echo "ok: all install-cloud-leaf-cert checks"
exit $fail
