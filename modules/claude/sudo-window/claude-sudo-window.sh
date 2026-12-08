#!/bin/sh
# claude-sudo-window.sh v3
# Time-limited passwordless sudo for Claude, with a plan, an expiry and
# an audit. Decision 0013 (options B + D); user approved 2026-12-06.
#
# Install ONCE, after reading this file (root must own the copy that
# runs, so Claude cannot change it later):
#   sudo install -o root -g root -m 0755 claude-sudo-window.sh \
#        /usr/local/sbin/claude-sudo-window
#   sudo /usr/local/sbin/claude-sudo-window install
# Then, for each window:
#   sudo /usr/local/sbin/claude-sudo-window grant [MINUTES]   (default 5, max 60)
# Commands:
#   install  boot-cleanup unit (removes a leftover grant at boot)
#   grant    show Claude's sudo plan, ask "yes", allow passwordless sudo
#            for the user for MINUTES, schedule expiry + audit
#   expire   remove the grant now and audit (also run by the timer/boot)
#   status   is a window open, until when
#
# Safeguards:
# - The plan (~USER/.local/state/claude-setup/sudo-plan.md) is only
#   shown and archived, never executed. The audit compares every command
#   sudo logged in the window against the plan's "$ sudo ..." lines.
# - The sudoers file is checked with visudo before it is put in place.
# - Expiry, three layers: (1) the rule itself carries NOTAFTER=<end, UTC>,
#   so sudo refuses after the end even if nothing removes the file
#   (v3: a timer was lost during a systemd upgrade, 2026-12-06;
#   sudo-rs has no NOTAFTER, so there only (2) and (3) apply);
#   (2) a transient timer removes the file and audits (AccuracySec=1s);
#   (3) at boot the cleanup unit removes any leftover grant.
# - Audit also lists files changed under /etc, new setuid files, and
#   changes to sudoers.d, passwd/shadow/group and authorized_keys.
#   Anything unplanned writes an ALERT file the start hook shows.
# - Marker /run/claude-sudo-window (readable by all): hooks can see that a
#   window is open (e.g. to block web reading during it).
# Logs: /var/log/claude-sudo-window/<time>/ (plan, sudo lines, audit).
set -eu

VER=v3
NAME=claude-sudo-window
SUDOERS=/etc/sudoers.d/90-claude-sudo-window
MARK=/run/claude-sudo-window
LOGROOT=/var/log/claude-sudo-window
OPEN=$LOGROOT/open.state   # survives a reboot (MARK in /run does not)
UNIT=/etc/systemd/system/claude-sudo-window-cleanup.service
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
say() { for t in "$@"; do echo "$t"; done; }
fail() { box "PROBLEM:" "$@"; exit 1; }

[ "$(id -u)" = 0 ] || fail "Run with sudo."
CMD=${1:-status}

# --- whose window ----------------------------------------------------
# The user is fixed at install time (file), not taken from the caller.
CONF=/etc/claude-sudo-window.conf
user_of() { sed -n 's/^USER=//p' "$CONF" 2>/dev/null | head -n 1; }

expire() {
  why=$1
  [ -e "$SUDOERS" ] || [ -e "$OPEN" ] || { echo "no window open"; return 0; }
  rm -f "$SUDOERS"
  ts=$(sed -n 's/^TS=//p' "$OPEN" 2>/dev/null); start=$(sed -n 's/^START=//p' "$OPEN" 2>/dev/null)
  rm -f "$MARK" "$OPEN"
  # 2. closed early or at boot: stop the pending expiry timer
  [ -n "$ts" ] && systemctl stop "claude-sudo-window-expire-$ts.timer" >/dev/null 2>&1 || true
  logger -t "$NAME" "window closed ($why); grant removed"
  [ -n "$ts" ] && audit "$ts" "$start" "$why"
  echo "window closed ($why)"
}

# As the user: root must never write into a folder the user owns (a
# planted symlink would let the user overwrite any file as root).
as_user() { runuser -u "$U" -- "$@"; }

audit() {
  set +e   # an audit must finish even if one check fails
  ts=$1; start=$2; why=$3; D=$LOGROOT/$ts; U=$(user_of); A=$D/audit.md
  # every command sudo logged for the user since the grant
  journalctl -q --no-pager -o cat --since "@$start" SYSLOG_IDENTIFIER=sudo 2>/dev/null \
    | grep "^ *$U : " | grep -v "COMMAND=$(command -v claude-sudo-window 2>/dev/null || echo /usr/local/sbin/claude-sudo-window)" \
    | sed -n 's/.*COMMAND=//p' > "$D/sudo-commands.txt" || true
  # planned commands: "$ sudo CMD ARGS" lines, CMD resolved to its path
  # compare without the command's folder: sudo may log /bin/true for
  # /usr/bin/true (seen on this server's journal, 2026-12-06)
  base() { sed 's|^[^ ]*/||'; }
  sed -n 's/^\$ sudo //p' "$D/plan.md" | base > "$D/planned.txt"
  unplanned=$(base < "$D/sudo-commands.txt" | grep -vxF -f "$D/planned.txt" || true)
  {
    echo "# sudo window audit ($ts, closed: $why)"
    echo
    echo "## Commands run with sudo ($(wc -l < "$D/sudo-commands.txt"))"
    sed 's/^/    /' "$D/sudo-commands.txt"
    echo
    if [ -n "$unplanned" ]; then echo "## NOT IN THE PLAN"; printf '%s\n' "$unplanned" | sed 's/^/    /'
    else echo "## All commands were in the plan"; fi
    echo
    echo "## Files changed under /etc during the window"
    find /etc -xdev -newer "$D/start.stamp" 2>/dev/null | sed 's/^/    /' | head -n 100
    echo
    echo "## Sensitive files changed"
    for f in /etc/passwd /etc/shadow /etc/group /etc/sudoers /root/.ssh/authorized_keys \
             "$(getent passwd "$U" | cut -d: -f6)/.ssh/authorized_keys"; do
      [ "$f" -nt "$D/start.stamp" ] && echo "    CHANGED: $f"
    done
    for f in /etc/sudoers.d/*; do [ -e "$f" ] && echo "    sudoers.d: ${f##*/}"; done
    echo
    echo "## New setuid/setgid files"
    nice find / -xdev \( -perm -4000 -o -perm -2000 \) -newer "$D/start.stamp" 2>/dev/null | sed 's/^/    /'
    echo
    echo "## Plan as granted"
    echo
    cat "$D/plan.md"
  } > "$A"
  H=$(getent passwd "$U" | cut -d: -f6); S=$H/.local/state/claude-setup
  as_user mkdir -p "$S"
  if [ -n "$unplanned" ] || grep -q "CHANGED:" "$A"; then
    # shellcheck disable=SC2016  # $1 expands in the user's shell
    echo "$(date '+%F %T %Z'): sudo window $ts: unplanned commands or sensitive changes. See $S/sudo-audit-latest.md" \
      | as_user sh -c 'cat > "$1"' _ "$S/ALERT-sudo-window"
  fi
  # one file per window, for the GitHub record (post-sudo-audits-to-github.sh)
  as_user mkdir -p "$S/sudo-audits"
  # shellcheck disable=SC2016  # $1 expands in the user's shell
  as_user sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$S/sudo-audits/$ts.md" < "$A"
  # written last: its presence means "audit finished"
  # shellcheck disable=SC2016  # $1 expands in the user's shell
  as_user sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$S/sudo-audit-latest.md" < "$A"
  logger -t "$NAME" "audit written: $A (unplanned: $(printf '%s' "$unplanned" | grep -c . || true))"
}

case "$CMD" in
  install)
    U=${SUDO_USER:-}
    [ -n "$U" ] && [ "$U" != root ] || fail "Run as: sudo $NAME install" "(from your normal user)."
    echo "USER=$U" > "$CONF"; chmod 644 "$CONF"
    mkdir -p "$LOGROOT"; chmod 750 "$LOGROOT"
    cat > "$UNIT" <<UNITEOF
[Unit]
Description=Remove a leftover Claude sudo window at boot (and audit it)
After=local-fs.target systemd-journald.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/$NAME expire boot

[Install]
WantedBy=multi-user.target
UNITEOF
    systemctl daemon-reload; systemctl enable "$(basename "$UNIT")" >/dev/null 2>&1
    box "INSTALLED $VER" "user: $U" "boot cleanup: $(systemctl is-enabled "$(basename "$UNIT")")"
    ;;
  grant)
    U=$(user_of); [ -n "$U" ] || fail "Not installed. Run:" "sudo $NAME install"
    MIN=${2:-5}
    case "$MIN" in [1-9]|[1-5][0-9]|60) ;; *) fail "MINUTES must be 1-60.";; esac
    [ ! -e "$SUDOERS" ] || fail "A window is already open." "sudo $NAME status"
    H=$(getent passwd "$U" | cut -d: -f6); PLAN=$H/.local/state/claude-setup/sudo-plan.md
    [ -s "$PLAN" ] || fail "No sudo plan from Claude:" "$PLAN"
    grep -q '^\$ sudo ' "$PLAN" || fail "The plan lists no" "'\$ sudo ...' commands."
    box "CLAUDE'S SUDO PLAN" "(read it all; only these" "commands should run)"
    # printable ASCII only: a plan must not hide text with control codes
    tr -cd '\11\12\40-\176' < "$PLAN"
    say "" "$LINE" "Open a $MIN-minute window" "for $U? Type yes:"
    read -r ans || ans=""
    [ "$ans" = yes ] || { box "Stopped. Nothing changed."; exit 3; }
    ts=$(date +%Y%m%d-%H%M%S); start=$(date +%s); D=$LOGROOT/$ts
    mkdir -p "$D"; chmod 750 "$D"; cp "$PLAN" "$D/plan.md"; touch "$D/start.stamp"
    tmp=$(mktemp /etc/sudoers.d/.claude-XXXXXX)
    # NOTAFTER (man sudoers, Date_Spec): sudo enforces the end itself; Z = UTC
    notafter=$(date -u -d "@$((start + MIN * 60))" +%Y%m%d%H%M%SZ)
    # sudo-rs (e.g. Ubuntu 25.10+) rejects NOTAFTER: fall back to the plain
    # rule; the timer and boot cleanup still end the window.
    echo "$U ALL=(ALL) NOTAFTER=$notafter NOPASSWD: ALL" > "$tmp"; chmod 0440 "$tmp"
    if ! visudo -cqf "$tmp" >/dev/null 2>&1; then
      echo "$U ALL=(ALL) NOPASSWD: ALL" > "$tmp"
      logger -t "$NAME" "this sudo has no NOTAFTER; expiry by timer only"
      say "Note: this sudo has no NOTAFTER;" "expiry relies on the timer."
    fi
    visudo -cqf "$tmp" || { rm -f "$tmp"; fail "visudo rejected the rule."; }
    printf 'TS=%s\nSTART=%s\nEND=%s\nUSER=%s\n' "$ts" "$start" "$((start + MIN * 60))" "$U" > "$OPEN"
    cp "$OPEN" "$MARK"; chmod 644 "$MARK"
    mv "$tmp" "$SUDOERS"
    systemd-run --quiet --unit="claude-sudo-window-expire-$ts" --on-active="${MIN}m" \
      --timer-property=AccuracySec=1s /usr/local/sbin/$NAME expire timer \
      || { rm -f "$SUDOERS" "$MARK" "$OPEN"; fail "Could not schedule expiry;" "grant removed."; }
    logger -t "$NAME" "window opened for $U, $MIN min, plan $D/plan.md"
    box "WINDOW OPEN: $MIN min" "until $(date -d "@$((start + MIN * 60))" '+%H:%M:%S')" "Close early:" "sudo $NAME expire"
    ;;
  expire) expire "${2:-manual}" ;;
  status)
    if [ -e "$OPEN" ]; then end=$(sed -n 's/^END=//p' "$OPEN"); echo "window OPEN until $(date -d "@$end" '+%H:%M:%S') ($(( (end - $(date +%s)) / 60 )) min left)"
    else echo "no window open"; fi ;;
  *) fail "Usage: $NAME install|grant [MIN]|expire|status" ;;
esac
