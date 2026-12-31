#!/bin/sh
# One console-runner step as root, from a gsu steps file (#4315, part of
# #1199). A steps file may hold plain words only, so the values that must
# not sit in the repo (target address, hostname, customer lines, login)
# are typed at the root terminal: each is read from /dev/tty, checked
# against a strict pattern, then passed on as ONE argument. The
# credential itself is typed (hidden) by credential_intake.py; it is
# never read, printed or put in argv here. Output: what the called script
# prints (pass/fail lines), never a typed value.
# Usage: gsu-console-step.sh MODE
#   provider intake survey survey-summary change change-summary check-log
#   export delete-cred check-done prune stop
# Test mode: CR_ROOT=DIR puts every path under DIR and reads DIR/tty.
set -eu
NAME=gsu-console-step
ROOT=${CR_ROOT:-}
LIB=$ROOT/usr/local/lib/console-runner
STATE=$ROOT/var/lib/console-runner
CREDDIR=$ROOT/dev/shm/cred-console-runner
CRED=$CREDDIR/cred
TTY=/dev/tty
[ -z "$ROOT" ] || TTY=$ROOT/tty
die() { echo "$NAME: $*" >&2; exit 2; }
# ask VAR "prompt" EREGEX: read one line from the terminal, refuse a
# line the pattern does not match (the line is not echoed back).
ask() {
  printf '%s: ' "$2" >&2
  IFS= read -r v <&3 || die "no terminal input for: $2"
  printf '%s\n' "$v" | grep -Eq "$3" || die "bad value for: $2"
  eval "$1=\$v"
}
ID='^[A-Za-z0-9._-]{1,40}$'
IP='^[0-9A-Fa-f:.]{2,45}$'
HOST='^[A-Za-z0-9.-]{1,100}$'
URL='^https://[A-Za-z0-9._:/-]{1,200}$'
LINE='^[A-Za-z0-9 ._:=/@,+-]{1,200}$'
USER='^[A-Za-z0-9._@-]{1,64}$'
PATHRE='^/[A-Za-z0-9._/-]{1,200}$'
SESS='^session\.[A-Za-z0-9]{6}$'
WORD='^[a-z0-9-]{1,40}$'
target() {
  ask SID "server id" "$ID"; ask IP "ip" "$IP"; ask HN "hostname" "$HOST"
}
session() {  # session VAR "prompt": a session dir name under the state dir
  _s=
  ask _s "$2" "$SESS"
  if [ ! -d "$STATE/$_s" ] || [ -L "$STATE/$_s" ]; then die "no such session dir"; fi
  eval "$1=$STATE/\$_s"
}
exec 3<"$TTY" || die "no terminal"
cd "$LIB" 2>/dev/null || die "missing $LIB (run install-console-runner.sh)"
[ $# -eq 1 ] || die "usage: $NAME MODE"
case "$1" in
  provider)
    ask PN "provider profile name" "$WORD"
    [ "$PN" != fake-console ] || die "fake-console is the built-in profile"
    ask PF "private profile file (absolute path)" "$PATHRE"
    if [ -L "$PF" ] || [ ! -f "$PF" ]; then die "profile is a symlink or not a regular file"; fi
    DEST=$LIB/providers/$PN.json
    if [ -L "$DEST" ]; then die "target is a symlink"; fi
    # copy first, check the copy (not the file the typist can still change)
    tmp=$(mktemp "$LIB/providers/.new.XXXXXX") || die "cannot write $LIB/providers"
    trap 'rm -f "$tmp"' EXIT
    cat "$PF" > "$tmp"
    python3 -I tools/check-console-provider "$tmp" >/dev/null || die "checker refused the profile"
    own="-o root -g root"; [ -z "$ROOT" ] || own=
    # shellcheck disable=SC2086
    install -m 0644 $own "$tmp" "$DEST.new" && mv -f "$DEST.new" "$DEST"
    echo "provider installed: $PN" ;;
  intake)
    install -d -m 0711 "$CREDDIR"
    owner=console-runner; timer=systemd
    [ -z "$ROOT" ] || { owner=none; timer=local; }
    exec python3 -I credential_intake.py intake --path "$CRED" \
      --owner "$owner" --timer "$timer" ;;
  survey)
    # no --render-consent: that path is a host path the box cannot see;
    # run_survey.py uses the renderer installed next to it (#4671)
    target
    ask BASE "base url" "$URL"; ask PROV "provider name" "$WORD"
    ask ACC "consent line" "$LINE"; ask LOGIN "sign-in user" "$USER"
    exec sh start-console-session.sh survey --driver playwright \
      --provider "providers/$PROV.json" --profile no-billing \
      --accepted "$ACC" --server-id "$SID" --ip "$IP" \
      --hostname "$HN" --base "$BASE" \
      --credential "$CRED" --sign-in-user "$LOGIN" ;;
  survey-summary)
    target; session S "survey session dir name"
    exec python3 -I survey_summary.py --survey "$S" --server-id "$SID" \
      --ip "$IP" --hostname "$HN" ;;
  change)
    target
    ask BASE "base url" "$URL"; ask PROV "provider name" "$WORD"
    ask KEY "public key file (absolute path)" "$PATHRE"
    session S "survey session dir name"
    ask OK "survey ok line" "$LINE"; ask APP "change line" "$LINE"
    ask LOGIN "sign-in user" "$USER"
    exec sh start-console-session.sh change --driver playwright \
      --provider "providers/$PROV.json" --ip "$IP" --hostname "$HN" \
      --base "$BASE" --server-id "$SID" --pubkey-file "$KEY" \
      --survey "$S" --survey-ok "$OK" --approved "$APP" \
      --credential "$CRED" --sign-in-user "$LOGIN" ;;
  change-summary)
    target; session S "change session dir name"
    exec python3 -I change_summary.py --change "$S" --server-id "$SID" \
      --ip "$IP" --hostname "$HN" ;;
  check-log)
    session S "session dir name"
    ask RECV "received log file (absolute path)" "$PATHRE"
    exec python3 -I log_sender.py check --local "$S/actions.jsonl" \
      --received "$RECV" ;;
  export)
    session S "session dir name"
    ask OUT "output file (absolute path, must not exist)" "$PATHRE"
    exec python3 -I export_session.py --session "$S" --out "$OUT" ;;
  delete-cred)
    exec python3 -I credential_intake.py delete --path "$CRED" ;;
  check-done)
    session S1 "survey session dir name"; session S2 "change session dir name"
    ask RECAP "recap file (absolute path)" "$PATHRE"
    ask RECV "received log file (absolute path)" "$PATHRE"
    exec python3 -I check_run_done.py --survey "$S1" --change "$S2" \
      --recap "$RECAP" --credential "$CRED" --received "$RECV" ;;
  prune)
    ask PN "profile name" "$WORD"
    P=$LIB/wiki/legal/consent-profiles/$PN.json
    [ -f "$P" ] || die "no profile $PN"
    sh start-console-session.sh prune --dry-run --profile "$P"
    ask GO "type yes to prune for real, anything else ends the run" '^[A-Za-z]{0,10}$'
    if [ "$GO" != yes ]; then echo "$NAME: no prune run (answer was not yes)"; exit 0; fi
    exec sh start-console-session.sh prune --profile "$P" ;;
  stop)
    ask CN "container name (empty: the one running)" '^(console-session-[A-Za-z0-9]{6})?$'
    if [ -n "$CN" ]; then exec sh start-console-session.sh stop "$CN"; fi
    exec sh start-console-session.sh stop ;;
  *) die "unknown mode: $1" ;;
esac
