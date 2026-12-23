#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # eval strings
# wiki/queue/2367.steps (#2367): the queue builds its plan, the pins
# match HEAD and pass check-steps-pins, and the pinned tree works: the
# pins are copied over a throwaway /opt tree and verify.cleared runs
# a sensor with a throwaway inputs dir (fresh input runs it, stale
# input is never cleared). Also the drop-in installer in a ROOT prefix.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=${STEPS:-$D/wiki/queue/2367.steps}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
pins() { awk '$1=="gsu-file"{print $2, $3, $4}' "$S"; }

# 1. the queue builds the plan from a throwaway repo
R=$T/repo; mkdir -p "$R/wiki/queue"
cp "$S" "$R/wiki/queue/2367.steps"
for f in wiki/queue/allowlist.txt wiki/queue/allowlist.d/2367.txt $(pins | cut -d' ' -f1); do
  mkdir -p "$R/$(dirname "$f")"; cp -p "$D/$f" "$R/$f"
done
g() { git -C "$R" "$@"; }
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
out=$(APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state \
  REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
  GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 2367 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "the installer run is planned" 'printf "%s\n" "$out" | grep -q "install-pain-inputs-dropin.sh"'

# 2. pins: every sensor, the catalog, sha256 of HEAD, imports pinned
bad=0
while read -r src dst sum; do
  [ "$dst" = "/opt/claude-setup/$src" ] || bad=1
  [ "$(sha256sum < "$D/$src" | cut -d' ' -f1)" = "$sum" ] || bad=1
done < <(pins)
ok "each pin: same path under /opt, sha256 matches" '[ $bad = 0 ]'
miss=""
for f in "$D"/modules/pain/sensors/* "$D/modules/pain/catalog.json"; do
  pins | grep -q "^${f#"$D"/} " || miss="$miss ${f#"$D"/}"
done
ok "every sensor and the catalog pinned${miss:+ (missing:$miss)}" '[ -z "$miss" ]'
ok "check-steps-pins passes" 'python3 "$D/tools/check-steps-pins" "$S" >/dev/null'

# 3. pinned tree: a copy of /opt (verify.py comes from 2360.steps;
# here the repo copy), then only the pins on top.
O=$T/opt/claude-setup; mkdir -p "$O/modules/pain"
[ -d /opt/claude-setup/modules ] && cp -r /opt/claude-setup/modules "$O/" 2>/dev/null
cp "$D/modules/pain/verify.py" "$O/modules/pain/"
rm -rf "$O/modules/pain/sensors" "$O/modules/sync"
while read -r src _ _; do
  mkdir -p "$O/$(dirname "$src")"; cp "$D/$src" "$O/$src"; chmod 0755 "$O/$src"
done < <(pins)
I=$T/inputs; mkdir -p "$I"
echo '{"deadlines": []}' > "$I/past-due"
echo '{"tasks": []}' > "$I/state-mismatch-hub-tasks"
echo '{"task_line": "", "cards": []}' > "$I/state-mismatch-board"
cl() { PAIN_INPUTS_DIR=$I python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import verify; sys.exit(0 if verify.cleared(sys.argv[2], "c1", sys.argv[1] + "/sensors") else 1)' "$O/modules/pain" "$1"; }
ok "fresh input: past-due sensor runs, cleared" 'cl past-due'
ok "fresh input: state-mismatch loads sync.py, cleared" 'cl state-mismatch'
echo '{"deadlines": [{"id": 1, "state": "pending", "due_at": 1}]}' > "$I/past-due"
ok "fresh input with a late deadline: not cleared" '! cl past-due'
echo '{"deadlines": []}' > "$I/past-due"; touch -d '2 hours ago' "$I/past-due"
ok "stale input: not cleared" '! cl past-due'
ok "catalog names only pinned sensors" 'python3 -I -c "import json,os,sys; c=json.load(open(sys.argv[1]+\"/catalog.json\")); s=[r.get(\"sensor\") for r in c[\"kinds\"].values()]; sys.exit(any(x and not os.path.isfile(sys.argv[1]+\"/sensors/\"+x) for x in s))" "$O/modules/pain"'

# 4. the drop-in installer in a ROOT prefix
printf '#!/bin/sh\necho "$@" >> %s/sc.log\n' "$T" > "$T/sc"; chmod +x "$T/sc"
F=$T/root/etc/systemd/system/pain-responder.service.d/50-pain-inputs.conf
ROOT=$T/root SYSTEMCTL=$T/sc sh "$O/modules/pain/install-pain-inputs-dropin.sh" >/dev/null
ok "drop-in installed at the new name" 'cmp -s "$F" "$D/modules/pain/pain-responder-inputs.conf"'
ok "drop-in adds the group and the dir" 'grep -qx "SupplementaryGroups=pain-inputs" "$F" && grep -qx "Environment=PAIN_INPUTS_DIR=/run/pain-inputs" "$F"'
ok "daemon-reload then restart" 'head -2 "$T/sc.log" | tr "\n" " " | grep -q "^daemon-reload restart pain-responder.service"'
ROOT=$T/root SYSTEMCTL=$T/sc sh "$O/modules/pain/install-pain-inputs-dropin.sh" --undo >/dev/null
ok "undo removes the drop-in" '[ ! -e "$F" ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
