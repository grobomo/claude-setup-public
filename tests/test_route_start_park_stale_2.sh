#!/bin/bash
# route-start (#2647): a stale dirty checkout is parked (stash -u,
# detach at origin/main), and the cleaner runs from origin/main, not
# the working copy. Fake origin + clone, fake HOME.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
G="git -c user.name=t -c user.email=t@example.invalid"
C=modules/system/maintenance/clean-own-tmp.sh
mkdir -p "$T/o" "$T/bin" "$T/home"
cd "$T/o" && git init -q -b main . && mkdir -p tools "${C%/*}"
for f in pain-raise silent-watch; do printf '#!/bin/sh\nexit 0\n' > tools/$f; done
cp "$D/tools/route-start-park" "$D/tools/run-worker-start-prep" tools/; chmod +x tools/*
echo 'echo MAIN >> "$HOME/clean.log"' > "$C"
git add -A && $G commit -qm main
git clone -q "$T/o" "$T/home/claude-setup-public"
cd "$T/home/claude-setup-public" || exit 1
git switch -q -c oldbranch
echo 'echo OLD >> "$HOME/clean.log"' > "$C"; echo wip > untracked.txt
OLD=2020-01-01T00:00:00
GIT_COMMITTER_DATE=$OLD $G commit -qam old --date=$OLD
echo 'echo OLD >> "$HOME/clean.log"' >> "$C"   # dirty
printf '#!/bin/sh\nexit 0\n' > "$T/bin/claude"; chmod +x "$T/bin/claude"
s=$(python3 -I - "$D/tools/route-start" <<'P'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rs", l))
l.exec_module(m)
print(m.run_script(0, ""))
P
)
HOME=$T/home PATH=$T/bin:$PATH timeout 60 bash -c "$s" </dev/null >"$T/out" 2>&1; sleep 2
R=$T/home/claude-setup-public
ok "stash holds the dirty work" 'git -C $R stash list | grep -q "park oldbranch"'
ok "untracked file stashed too" '[ ! -e $R/untracked.txt ]'
ok "detached at origin/main" '[ "$(git -C $R rev-parse HEAD)" = "$(git -C $R rev-parse origin/main)" ] && ! git -C $R symbolic-ref -q HEAD >/dev/null'
ok "origin/main cleaner ran" 'grep -q MAIN $T/home/clean.log'
ok "no old cleaner ran" '! grep -q OLD $T/home/clean.log'
# recent + dirty: not parked, but cleaner still from origin/main
git -C $R switch -q -c b2 origin/main
cd $R && $G commit -q --allow-empty -m new
echo x > fresh.txt; echo 'echo OLD >> "$HOME/clean.log"' > "$C"; : > "$T/home/clean.log"
HOME=$T/home PATH=$T/bin:$PATH timeout 60 bash -c "$s" </dev/null >"$T/out" 2>&1; sleep 2
ok "fresh dirty checkout not parked" '[ -e $R/fresh.txt ]'
ok "fresh checkout: main cleaner, not the tree copy" 'grep -q MAIN $T/home/clean.log && ! grep -q OLD $T/home/clean.log'
if [ "$fails" = 0 ]; then echo PASS; else echo "$fails failed"; cat "$T/out"; exit 1; fi
