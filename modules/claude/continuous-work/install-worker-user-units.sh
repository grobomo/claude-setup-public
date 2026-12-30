#!/bin/sh
# deploy-rerun: no
# (installs worker units for whoever runs it: route-start runs it as each worker, not deploy-main)
# install-worker-user-units.sh (#1202): each worker installs its own
# systemd user units from worker-user-units.txt. Idempotent: copies
# NAME.service / NAME.timer to ~/.config/systemd/user/ only when the
# content differs, daemon-reload once if any changed, then
# `enable --now NAME.timer` (or NAME.service with no timer) when it is
# not enabled yet (a failure shows the last stderr line, #1825). One log line per unit on stdout. Never fails the
# caller: exit 0 always; problems are "FAIL" lines.
# Also retires units in retired-units.d (#2548).
# Run by route-start before each worker run. By hand: run it as the
# worker. Env (tests): REPO (clone root), SYSTEMCTL (systemctl).
REPO=${REPO:-$(cd "$(dirname "$0")/../../.." && pwd)}
LIST=$REPO/modules/claude/continuous-work/worker-user-units.txt
U=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
SC=${SYSTEMCTL:-systemctl}
# Under sudo there is no XDG_RUNTIME_DIR: systemctl --user needs it.
R=/run/user/$(id -u)
if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -d "$R" ]; then
  XDG_RUNTIME_DIR=$R; export XDG_RUNTIME_DIR
fi
[ -f "$LIST" ] || { echo "user-units: FAIL no $LIST"; exit 0; }
mkdir -p "$U" || { echo "user-units: FAIL mkdir $U"; exit 0; }
changed="" todo=""
while read -r name dir _; do
  case $name in ''|'#'*) continue ;; esac
  case $name$dir in *..*|*/./*) echo "user-units: FAIL bad line $name"; continue ;; esac
  s=$REPO/$dir/$name.service
  [ -f "$s" ] || { echo "user-units: FAIL $name: no $dir/$name.service"; continue; }
  unit=$name.service; files=$s
  [ -f "$REPO/$dir/$name.timer" ] && { unit=$name.timer; files="$s $REPO/$dir/$name.timer"; }
  copied=""
  for f in $files; do
    b=$(basename "$f")
    cmp -s "$f" "$U/$b" && continue
    if ! { cp "$f" "$U/$b.new" && mv "$U/$b.new" "$U/$b"; }; then
      echo "user-units: FAIL $name: copy $b"; continue 2
    fi
    copied="${copied:+$copied,}$b"
  done
  [ -n "$copied" ] && changed=1
  todo="$todo $name:$unit:$copied"
done < "$LIST"
# #2548: retire OLD units named in retired-units.d (read only; the
# same list install-continuous-work.sh reads). Only units this worker
# has installed (OLD.timer present); one reload shared with the copy.
RET=$REPO/modules/claude/continuous-work/retired-units.d
for RF in "$RET"/*; do [ -f "$RF" ] || continue
while read -r old _new card _; do
  case $old in ''|'#'*|*/*|*..*) continue ;; esac
  [ -f "$U/$old.timer" ] || continue
  $SC --user disable --now "$old.timer" >/dev/null 2>&1 || true
  # a unit with a .path still needs its .service (#2571)
  if rm -f "$U/$old.timer" &&
     { [ -e "$U/$old.path" ] || rm -f "$U/$old.service"; }; then
    changed=1; echo "user-units: $old retired (#$card)"
  else
    echo "user-units: FAIL $old: remove"
  fi
done < "$RF"
done
[ -n "$changed" ] && { $SC --user daemon-reload ||
  echo "user-units: FAIL daemon-reload"; }
for t in $todo; do
  name=${t%%:*}; rest=${t#*:}; unit=${rest%%:*}; c=${rest#*:}
  if $SC --user is-enabled --quiet "$unit" 2>/dev/null; then
    echo "user-units: $name ok${c:+ (copied $c)}"
  elif err=$($SC --user enable --now "$unit" 2>&1 >/dev/null); then
    echo "user-units: $name enabled $unit${c:+ (copied $c)}"
  else
    # #1825: say why (last stderr line, 200 chars, one line)
    err=$(printf '%s\n' "$err" | tail -n 1 | tr -cd '[:print:]' | cut -c1-200)
    echo "user-units: FAIL $name: enable --now $unit${err:+: $err}"
  fi
done
exit 0
