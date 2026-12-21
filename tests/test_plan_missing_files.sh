#!/usr/bin/env bash
# Test tools/plan-missing-files (#1921) on a fixture plan and a temp git repo.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
tool=${PLAN_MISSING_FILES:-$root/tools/plan-missing-files}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }

r=$tmp/repo; mkdir -p "$r/wiki/plans" "$r/modules/have" "$r/dirok"
echo x > "$r/modules/have/present.py"; echo x > "$r/dirok/f"
cat > "$r/wiki/plans/rebuild-phase-9.md" <<'PLAN'
# Fixture
Intro line with `modules/nope/intro.py` is not a step.
1. Present. Files: `modules/have/present.py`.
2. Missing. Files: `modules/gone/absent.py`, `modules/have/present.py`.
3. Dirs. Files: `dirok/`, `dirmissing/sub/`.
4. Placeholder. Title "#NNN x". Files: `wiki/rca/NNN-x.md`, `GET /events`, `bare.json`.
5. Deleted. Files: `modules/old/legacy.py` is deleted here. New: `modules/new/fresh.py`.
PLAN
git -C "$r" init -q && git -C "$r" add -A &&
  git -C "$r" -c user.name=t -c user.email=t@t commit -qm fixture
git -C "$r" branch -M main
# plan files are read from the working tree; add one that is not in the ref
echo '6. Only in tree. `extra/only.py`' >> "$r/wiki/plans/rebuild-phase-9.md"

out=$("$tool" --repo "$r" --ref main)
want=$(printf '%s\n' \
  'rebuild-phase-9 step 2, modules/gone/absent.py' \
  'rebuild-phase-9 step 3, dirmissing/sub/' \
  'rebuild-phase-9 step 5, modules/new/fresh.py' \
  'rebuild-phase-9 step 6, extra/only.py')
[ "$out" = "$want" ] && ok "text output" || { bad "text output"; echo "$out"; }

echo "$out" | grep -q 'present.py' && bad "present file listed" || ok "present file not listed"
echo "$out" | grep -q 'dirok' && bad "existing dir listed" || ok "existing dir not listed"
echo "$out" | grep -qE 'NNN|events|bare|legacy' && bad "placeholder/route/bare/deleted listed" || ok "skips ignored"

j=$("$tool" --repo "$r" --ref main --json)
python3 -I -c 'import json,sys; d=json.loads(sys.argv[1]); assert len(d)==4 and d[0]=={"plan":"rebuild-phase-9","step":2,"path":"modules/gone/absent.py"}, d' "$j" \
  && ok "json" || bad "json"

"$tool" --repo "$r" --ref nosuchref >/dev/null 2>&1 && bad "bad ref accepted" || ok "bad ref fails"
[ $fail = 0 ] && echo "ALL OK"; exit $fail
