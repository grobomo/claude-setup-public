#!/bin/bash
# shellcheck disable=SC2016  # eval strings
# wiki/queue/2128.steps (#2128): the plan builds from it, and
# tests/live/check-worker-live.sh (C1-C3) passes and fails right
# against a fake sudo, systemctl, getent and /proc.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2128.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R=$T/repo; mkdir -p "$R"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/2128.txt $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
  mkdir -p "$R/$(dirname "$f")"; cp -p "$D/$f" "$R/$f"
done
g() { git -C "$R" "$@"; }
git init -q --bare "$T/o.git"
g init -q -b main && g remote add origin "$T/o.git"
g add -A && g commit -qm base && g push -q origin HEAD:main && g fetch -q
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
out=$(APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/plans STATE_DIR=$T/state \
  REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
  GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 2128 2>&1); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
ok "claude2 is added to the hub" 'printf "%s\n" "$out" | grep -q "install-hub.sh claude claude2"'
ok "the worker check is planned" 'printf "%s\n" "$out" | grep -q "check-worker-live.sh claude2"'
ok "installer runs before the checks" '[ "$(grep -n "^/opt" "$D/$S" | head -1 | grep -c install-hub)" = 1 ]'

# check-worker-live.sh with fakes. Fake sudo: drop "-n -u U --" and
# run the rest with an empty env (sudo env_reset), so C1 sees only
# what is passed as env args. FAKE_LEAK keeps the env (a bad sudo).
F=$T/fake; mkdir -p "$F/bin" "$F/proc/42"
cat > "$F/bin/sudo" <<'S'
#!/bin/sh
shift 3; [ "$1" = -- ] && shift
[ "$1" = test ] && { [ -n "${FAKE_NOSOCK:-}" ] && exit 1; exit 0; }
[ -n "${FAKE_LEAK:-}" ] && exec "$@"
exec env -i PATH="$PATH" FAKE_LINGER="${FAKE_LINGER:-}" "$@"
S
printf '#!/bin/sh\n[ -n "$FAKE_LINGER" ] || { echo no bus >&2; exit 1; }\n' > "$F/bin/systemd-run"
printf '#!/bin/sh\necho 42\n' > "$F/bin/systemctl"
printf '#!/bin/sh\necho claude-hub:x:977:\n' > "$F/bin/getent"
chmod +x "$F/bin/"*
L=$D/tests/live/check-worker-live.sh
me=$(id -un)
run() {
  printf 'Name:\tx\nGroups:\t%s\n' "$1" > "$F/proc/42/status"; shift
  env "$@" PATH="$F/bin:$PATH" SUDO=sudo PROC="$F" SYSTEMCTL=systemctl \
    GETENT=getent SOCK=/x sh "$L" "$me" 2>&1
}
o=$(run "10 977" FAKE_LINGER=1); rc=$?
ok "all pass (rc $rc)" '[ $rc = 0 ] && printf "%s\n" "$o" | grep -q "^ok: worker live check"' || printf '%s\n' "$o"
o=$(run "10 977" FAKE_LINGER=1 FAKE_LEAK=1); rc=$?
ok "C1 fails when sudo keeps the env" '[ $rc = 1 ] && printf "%s\n" "$o" | grep -q "^FAIL: C1 sudo kept"'
o=$(run "10 977"); rc=$?
ok "C2 fails without linger" '[ $rc = 1 ] && printf "%s\n" "$o" | grep -q "^FAIL: C2"'
o=$(run "10 977" FAKE_LINGER=1 FAKE_NOSOCK=1); rc=$?
ok "C3 fails when the socket is not writable" '[ $rc = 1 ] && printf "%s\n" "$o" | grep -q "^FAIL: C3 .* cannot write"'
o=$(run "10 9770" FAKE_LINGER=1); rc=$?
ok "C3 fails when the user manager lacks the gid" '[ $rc = 1 ] && printf "%s\n" "$o" | grep -q "lacks gid 977"'
o=$(env -u SUDO sh "$L" "$me" 2>&1); rc=$?
ok "refuses to run as non-root without test env" '[ $rc = 1 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
