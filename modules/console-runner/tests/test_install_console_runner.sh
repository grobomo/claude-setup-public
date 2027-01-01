#!/bin/bash
# Tests for install-console-runner.sh (#1304). No root needed.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/install-console-runner.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
inst() { CR_ROOT=$1 sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }
tree_hash() { find "$1" -type f -exec sha256sum {} + | sort | sha256sum; }

mkdir "$T/a"
if inst "$T/a" --dry-run && [ -z "$(ls -A "$T/a")" ] && grep -q "dry run" "$T/out"
then ok "dry run writes nothing"; else bad "dry run writes nothing"; fi

inst "$T/a"
if [ "$(stat -c %a "$T/a/var/lib/console-runner")" = 700 ] &&
  grep -Eq "^IMAGE=.*@sha256:[0-9a-f]{64}$" "$T/a/etc/console-runner/image.conf" &&
  [ -f "$T/a/usr/local/lib/console-runner/console_runner.py" ]
then ok "install creates state 0700, pinned image.conf, code"
else bad "install creates state 0700, pinned image.conf, code"; fi

h1=$(tree_hash "$T/a")
if inst "$T/a" && [ "$h1" = "$(tree_hash "$T/a")" ]
then ok "second run succeeds and changes nothing"
else bad "second run succeeds and changes nothing"; fi

mkdir -p "$T/b/etc/console-runner" "$T/victim"
ln -s "$T/victim/x" "$T/b/etc/console-runner/image.conf"
if ! inst "$T/b" && grep -q "refusing symlink" "$T/err" &&
  [ ! -e "$T/victim/x" ] && [ ! -e "$T/b/var" ] && [ ! -e "$T/b/usr" ]
then ok "symlinked file: refused, nothing written"
else bad "symlinked file: refused, nothing written"; fi

mkdir -p "$T/c/var" "$T/victim2"
ln -s "$T/victim2" "$T/c/var/lib"
if ! inst "$T/c" && [ -z "$(ls -A "$T/victim2")" ]
then ok "symlinked parent: refused, nothing written"
else bad "symlinked parent: refused, nothing written"; fi

ln -s "$T/a" "$T/rootlink"
if ! inst "$T/rootlink"; then ok "symlinked root: refused"
else bad "symlinked root: refused"; fi

if [ "$(id -u)" != 0 ]; then
  if ! sh "$S" >/dev/null 2>&1; then ok "non-root real run refused"
  else bad "non-root real run refused"; fi
fi

mkdir "$T/d" "$T/copy"
cp "$S" "$D/console_runner.py" "$T/copy/"
sed 's/@sha256:[0-9a-f]*/:latest/' "$D/Containerfile" > "$T/copy/Containerfile"
if ! CR_ROOT=$T/d sh "$T/copy/install-console-runner.sh" >/dev/null 2>&1 &&
  [ -z "$(ls -A "$T/d")" ]
then ok "tag-pinned image refused"; else bad "tag-pinned image refused"; fi

if grep -Eq "^FROM [a-z0-9./-]+@sha256:[0-9a-f]{64}$" "$D/Containerfile"
then ok "Containerfile FROM is a digest"
else bad "Containerfile FROM is a digest"; fi

# Installed copy runs one fake survey (#3465): no --render-consent.
L=$T/a/usr/local/lib/console-runner
cat > "$T/survey.py" <<'PY'
import os, subprocess, sys
M, L, O = sys.argv[1:4]
sys.path.insert(0, M)
from fake_console import FakeConsole
line = subprocess.run([os.path.join(L, "tools", "render-consent"),
    "no-billing"], capture_output=True, text=True
    ).stdout.strip().splitlines()[-1]
c = FakeConsole()
try:
    r = subprocess.run([sys.executable, "-I",
        os.path.join(L, "run_survey.py"), "--driver", "fake",
        "--provider", os.path.join(L, "providers", "fake-console.json"),
        "--profile", "no-billing", "--accepted", line,
        "--server-id", "srv-1", "--ip", "203.0.113.10",
        "--hostname", "web1.example.test", "--base", c.base,
        "--out", O], capture_output=True, text=True)
finally:
    c.close() if hasattr(c, "close") else None
sys.stderr.write(r.stderr)
sys.exit(r.returncode)
PY
if python3 -I "$T/survey.py" "$D" "$L" "$T/run" 2>"$T/serr" &&
  grep -q "survey done" "$T/run/actions.jsonl"
then ok "installed run_survey.py runs a fake survey"
else bad "installed run_survey.py runs a fake survey: $(head -c 300 "$T/serr")"; fi

for f in run_change.py pw_driver.py log_sender.py; do
  if [ -f "$L/$f" ]; then ok "install copies $f (#3475, #3480)"
  else bad "install copies $f (#3475, #3480)"; fi
done
mkdir "$T/dry"
if inst "$T/dry" --dry-run && grep -q "log_sender.py" "$T/out" &&
  grep -q "pw_driver.py" "$T/out"
then ok "dry-run text names pw_driver.py and log_sender.py"
else bad "dry-run text names pw_driver.py and log_sender.py"; fi

# Host copy of the summary scripts and session starter (#3592, pin of #1199).
mode_ok=1
for f in survey_summary.py change_summary.py credential_intake.py; do
  [ "$(stat -c %a "$L/$f")" = 644 ] || mode_ok=0
done
[ "$(stat -c %a "$L/start-console-session.sh")" = 755 ] || mode_ok=0
if [ "$mode_ok" = 1 ]; then ok "install copies the 3 py files 0644 and start-console-session.sh 0755 (#3592)"
else bad "install copies the 3 py files 0644 and start-console-session.sh 0755 (#3592)"; fi

if python3 -I "$L/survey_summary.py" --survey "$T/run" --server-id srv-1 \
  --ip 203.0.113.10 --hostname web1.example.test >"$T/sum" 2>"$T/sumerr" &&
  tail -n 1 "$T/sum" | grep -q '^survey ok srv-1 '
then ok "installed survey_summary.py prints survey ok on the fake survey (#3592)"
else bad "installed survey_summary.py prints survey ok on the fake survey (#3592): $(head -c 300 "$T/sumerr")"; fi

if inst "$T/dry" --dry-run && grep -q "survey_summary.py" "$T/out" &&
  grep -q "change_summary.py" "$T/out" && grep -q "credential_intake.py" "$T/out" &&
  grep -q "start-console-session.sh" "$T/out"
then ok "dry-run text names the four files (#3592)"
else bad "dry-run text names the four files (#3592)"; fi

# export_session.py in the installed copy (#3686, pin of #1199).
if [ -f "$L/export_session.py" ] && [ "$(stat -c %a "$L/export_session.py")" = 644 ] &&
  [ "$(sha256sum < "$L/export_session.py")" = "$(sha256sum < "$D/export_session.py")" ]
then ok "install copies export_session.py 0644, same sha256 (#3686)"
else bad "install copies export_session.py 0644, same sha256 (#3686)"; fi

if python3 -I "$L/export_session.py" --session "$T/run" --out "$T/exp.tgz" \
  >"$T/exp" 2>"$T/experr" && [ -s "$T/exp.tgz" ] &&
  tail -n 1 "$T/exp" | grep -q '^export ok '
then ok "installed export_session.py exports the fake survey (#3686)"
else bad "installed export_session.py exports the fake survey (#3686): $(head -c 300 "$T/experr")"; fi

if inst "$T/dry" --dry-run && grep -q "export_session.py" "$T/out"
then ok "dry-run text names export_session.py (#3686)"
else bad "dry-run text names export_session.py (#3686)"; fi

# check_run_done.py in the installed copy (#3832, pin of #1199).
if [ -f "$L/check_run_done.py" ] && [ "$(stat -c %a "$L/check_run_done.py")" = 644 ] &&
  [ "$(sha256sum < "$L/check_run_done.py")" = "$(sha256sum < "$D/check_run_done.py")" ]
then ok "install copies check_run_done.py 0644, same sha256 (#3832)"
else bad "install copies check_run_done.py 0644, same sha256 (#3832)"; fi
if inst "$T/dry" --dry-run && grep -q "check_run_done.py" "$T/out"
then ok "dry-run text names check_run_done.py (#3832)"
else bad "dry-run text names check_run_done.py (#3832)"; fi

# sign_in.py in the installed copy (#4095, pin of #4079).
if [ -f "$L/sign_in.py" ] && [ "$(stat -c %a "$L/sign_in.py")" = 644 ] &&
  [ "$(sha256sum < "$L/sign_in.py")" = "$(sha256sum < "$D/sign_in.py")" ]
then ok "install copies sign_in.py 0644, same sha256 (#4095)"
else bad "install copies sign_in.py 0644, same sha256 (#4095)"; fi
if inst "$T/dry" --dry-run && grep -q "sign_in.py" "$T/out"
then ok "dry-run text names sign_in.py (#4095)"
else bad "dry-run text names sign_in.py (#4095)"; fi
if (cd / && env -u PYTHONPATH python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import sign_in; print(sign_in.__file__)' "$L") >"$T/si" 2>"$T/sierr" &&
  grep -qx "$L/sign_in.py" "$T/si"
then ok "installed sign_in.py imports with only the installed dir on sys.path (#4095)"
else bad "installed sign_in.py imports from the installed dir (#4095): $(head -c 300 "$T/sierr")"; fi

if [ -x "$L/tools/check-console-provider" ] &&
  python3 -I "$L/tools/check-console-provider" "$L/providers/fake-console.json" | grep -q '^profile ok'
then ok "installed copy has check-console-provider (#3845)"
else bad "installed copy has check-console-provider (#3845)"; fi

for n in sign_in.py check_run_done.py export_session.py survey_summary.py change_summary.py credential_intake.py start-console-session.sh run_survey.py log_sender.py pw_driver.py tools/render-consent providers; do
  mkdir -p "$T/s_$n"; rm -rf "$T/s_$n"; mkdir -p "$T/s_$n/usr/local/lib/console-runner/$(dirname "$n")"
  ln -s "$T/victim" "$T/s_$n/usr/local/lib/console-runner/$n"
  if ! inst "$T/s_$n" && grep -q "refusing symlink" "$T/err" &&
    [ ! -e "$T/s_$n/var" ] && [ ! -e "$T/s_$n/etc" ]
  then ok "symlink at $n: refused, nothing written"
  else bad "symlink at $n: refused, nothing written"; fi
done

# Loading a sha256-checked image tar (#4814).
mkdir "$T/fk"
DG=sha256:$(printf 'x' | sha256sum | cut -d' ' -f1)
cat > "$T/fk/runuser" <<'XEOF'
#!/bin/sh
[ "$1" = -u ] && shift 2; [ "$1" = -- ] && shift
exec "$@"
XEOF
cat > "$T/fk/podman" <<XEOF
#!/bin/sh
echo "\$*" >> "$T/fk/calls"
[ "\$1" = image ] && echo "$DG"
exit 0
XEOF
chmod +x "$T/fk/runuser" "$T/fk/podman"
printf 'tar' > "$T/img.tar"
GOOD=$(sha256sum < "$T/img.tar" | cut -d' ' -f1)
ZERO=$(printf '0%.0s' $(seq 64))
ti() { : > "$T/fk/calls"; CR_ROOT=$1 PODMAN=$T/fk/podman RUNUSER=$T/fk/runuser sh "$S" "${@:2}" >"$T/out" 2>"$T/err"; }
mkdir "$T/t1"; inst "$T/t1"; h=$(tree_hash "$T/t1")
if ! ti "$T/t1" --image-tar "$T/img.tar" --image-sha256 "$ZERO" --image-name localhost/box &&
  [ ! -s "$T/fk/calls" ] && [ "$h" = "$(tree_hash "$T/t1")" ]
then ok "wrong sha256: exit 1, no podman call, image.conf unchanged"
else bad "wrong sha256: exit 1, no podman call, image.conf unchanged"; fi
if ti "$T/t1" --image-tar "$T/img.tar" --image-sha256 "$GOOD" --image-name localhost/box &&
  grep -q "^load -i $T/img.tar\$" "$T/fk/calls" &&
  [ "$(grep -c '^IMAGE=' "$T/t1/etc/console-runner/image.conf")" = 1 ] &&
  grep -qx "IMAGE=localhost/box@$DG" "$T/t1/etc/console-runner/image.conf"
then ok "right sha256: load, one IMAGE=NAME@digest line"
else bad "right sha256: load, one IMAGE=NAME@digest line"; fi
ln -s "$T/img.tar" "$T/link.tar"
mkdir "$T/t2"
for a in "--image-tar rel.tar" "--image-tar $T/link.tar" "--image-tar $T/none.tar" "--image-sha256 ABC" "--image-name localhost/box:v1" "--image-name x@sha256:aa"; do
  case $a in
    "--image-tar "*) set -- $a --image-sha256 "$GOOD" --image-name localhost/box ;;
    "--image-sha256 "*) set -- --image-tar "$T/img.tar" $a --image-name localhost/box ;;
    *) set -- --image-tar "$T/img.tar" --image-sha256 "$GOOD" $a ;;
  esac
  ti "$T/t2" "$@"; rc=$?
  if [ $rc = 2 ] && [ ! -s "$T/fk/calls" ] && [ -z "$(ls -A "$T/t2")" ]
  then ok "bad flag ($a): exit 2, nothing done"; else bad "bad flag ($a): exit 2, nothing done (rc $rc)"; fi
done
printf '#!/bin/sh\necho sha256:short\n' > "$T/fk/podman2"; chmod +x "$T/fk/podman2"
mkdir "$T/t3"
if ! CR_ROOT=$T/t3 PODMAN=$T/fk/podman2 RUNUSER=$T/fk/runuser sh "$S" --image-tar "$T/img.tar" --image-sha256 "$GOOD" --image-name localhost/box >/dev/null 2>&1 &&
  [ -z "$(ls -A "$T/t3")" ]
then ok "bad digest from podman: refused, nothing written"; else bad "bad digest from podman: refused, nothing written"; fi
mkdir "$T/t4"
if ti "$T/t4" --dry-run --image-tar "$T/img.tar" --image-sha256 "$GOOD" --image-name localhost/box &&
  grep -q "podman load" "$T/out" && [ ! -s "$T/fk/calls" ] && [ -z "$(ls -A "$T/t4")" ]
then ok "dry run names the planned load, calls nothing"; else bad "dry run names the planned load, calls nothing"; fi

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
