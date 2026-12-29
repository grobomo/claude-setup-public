#!/bin/bash
# test_janitor.sh: run-janitor.py on a fixture tree (#3975).
# shellcheck disable=SC2016,SC2034 # checks are eval-ed strings
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
J="$H/run-janitor.py"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2" >/dev/null 2>&1; then echo "ok   $1"
  else echo "FAIL $1"; fail=1; fi; }
R=$T/root; P=$T/st/purgatory/fx
mkdir -p "$R/sub" "$T/out" "$T/repo" "$T/units" "$T/bin"
cd "$R" || exit 1
git init -q . && git config user.email t@t && git config user.name t
echo backed >sub/backed.txt; git add sub/backed.txt
git commit -qm fx
for f in sub/old.txt ref.txt nb.txt rs.txt; do echo "$f" >"$f"; done
echo new >new.txt
echo outside >"$T/out/o.txt"
ln -s "$T/out/o.txt" link.txt; ln -s "$T/out" linkdir
# hash before touch: reading bumps atime (relatime)
sha0=$(sha256sum <sub/old.txt | cut -d' ' -f1)
old=$(date -d '-40 days' '+%Y%m%d%H%M')
touch -h -t "$old" sub/old.txt sub/backed.txt ref.txt nb.txt rs.txt \
  "$T/out/o.txt" link.txt linkdir
echo "x $R/ref.txt" >"$T/repo/c.conf"
git -C "$T/repo" init -q; git -C "$T/repo" add c.conf
rsz=$(stat -c %s rs.txt)
cat >"$T/bin/restic" <<R2
#!/bin/sh
[ "\$3" = "$R/rs.txt" ] || { echo '[]'; exit 0; }
echo '[{"snapshot":"abc123","matches":[{"path":"$R/rs.txt","size":$rsz}]}]'
R2
chmod +x "$T/bin/restic"
echo "fx $R" >"$T/roots.conf"
export JANITOR_STATE=$T/st JANITOR_REPO=$T/repo JANITOR_UNIT_DIR=$T/units
export JANITOR_RESTIC=$T/bin/restic JANITOR_DELETE_FLAG=$T/flag
run() { python3 -I "$J" --conf "$T/roots.conf" "$@"; }
L=$T/st/log.jsonl
run >"$T/dry"
t "dry run moves nothing, logs nothing" '[ -f sub/old.txt ] && [ ! -f "$L" ] && grep -q "would move: $R/sub/old.txt" "$T/dry"'
run --apply >"$T/o1"
t "old file moved, relative path kept" '[ ! -e sub/old.txt ] && [ -f "$P/sub/old.txt" ]'
t "dry run did not reset ages (O_NOATIME)" '[ -f "$P/nb.txt" ]'
t "new file stays" '[ -f new.txt ] && [ ! -e "$P/new.txt" ]'
t "referenced file stays, skip logged" '[ -f ref.txt ] && grep -q "\"$R/ref.txt\".*named in a repo" "$L"'
t "symlink refused and logged" '[ -L link.txt ] && grep -q "link.txt.*symlink, refused" "$L"'
t "symlinked parent not followed" '[ -f "$T/out/o.txt" ] && [ ! -e "$P/linkdir" ] && grep -q "linkdir.*symlinked dir" "$L"'
python3 -I "$J" --conf "$T/roots.conf" restore "$R/sub/old.txt" >/dev/null
t "restore brings it back, same sha256" '[ "$(sha256sum <sub/old.txt | cut -d" " -f1)" = "$sha0" ] && [ ! -e "$P/sub/old.txt" ]'
t "restore logged" 'grep -q "\"restore\".*sub/old.txt" "$L"'
echo older >"$P/cl.txt"; echo newer >cl.txt; touch -t "$old" cl.txt
run --apply >/dev/null
t "move clash: older purgatory copy kept" '[ "$(cat "$P/cl.txt")" = older ] && [ "$(cat cl.txt)" = newer ] && grep -q "cl.txt.*purgatory copy exists" "$L"'
echo pc >"$P/rc.txt"; echo live >rc.txt
python3 -I "$J" --conf "$T/roots.conf" restore "$R/rc.txt" >/dev/null 2>&1
t "restore clash: refused, both kept" '[ $? != 0 ] && [ "$(cat rc.txt)" = live ] && [ "$(cat "$P/rc.txt")" = pc ]'
export JANITOR_NOW=$(( $(date +%s) + 61 * 86400 ))
run --apply >/dev/null
t "no flag: backed-up file kept" '[ -f "$P/sub/backed.txt" ] && grep -q "backed.txt.*git:.*deletes off" "$L"'
touch "$T/flag"
run --apply >/dev/null
t "flag: git-backed file deleted" '[ ! -e "$P/sub/backed.txt" ] && grep -q "\"delete\".*backed.txt.*git:" "$L"'
t "flag: restic-backed file deleted" '[ ! -e "$P/rs.txt" ] && grep -q "\"delete\".*rs.txt.*restic:abc123" "$L"'
t "not backed up: skipped with reason" '[ -f "$P/nb.txt" ] && grep -q "nb.txt.*no git or restic backup" "$L"'
t "every line has all fields" 'python3 -I -c "
import json,sys
k={\"time\",\"action\",\"path\",\"size\",\"sha256\",\"rule\",\"backup_ref\",\"reason\"}
sys.exit(any(set(json.loads(l))!=k for l in open(sys.argv[1])))" "$L"'
t ".git never moved" '[ ! -e "$P/.git" ] && git -C "$R" log -1 >/dev/null'
t "bad usage exits 2" 'run bogus; [ $? = 2 ]'
# Roots are behavior (#4007): the shipped conf moves old files
# under the claims-raw and disk-snapshots state dirs.
X=$T/xdg/claude-setup; mkdir -p "$X/claims-raw" "$X/disk-snapshots"
for d in claims-raw disk-snapshots; do
  echo "$d" >"$X/$d/a.json"; touch -t "$old" "$X/$d/a.json"; done
XDG_STATE_HOME=$T/xdg JANITOR_STATE=$T/st2 JANITOR_REPO=$T/repo \
  JANITOR_UNIT_DIR=$T/units python3 -I "$J" --conf "$H/janitor-roots.conf" --apply >/dev/null
for d in claims-raw disk-snapshots; do
  t "real conf: old file under $d moved" '[ ! -e "$X/$d/a.json" ] && [ -f "$T/st2/purgatory/$d/a.json" ]'
done
# Map guard (#4014): run-cleanups.sh starts the janitor, so a change
# to it must run this test (line in tools/local-tests.d/janitor-1728.conf).
t "cleanups change runs this test" '(cd "$H/../../.." && tools/run-local-tests --list modules/monitoring/cleanups/run-cleanups.sh) | grep -qx "bash modules/monitoring/janitor/tests/test_janitor.sh"'
exit $fail
