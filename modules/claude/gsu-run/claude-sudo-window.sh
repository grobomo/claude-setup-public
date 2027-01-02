#!/bin/sh
# claude-sudo-window.sh v18
# Time-limited passwordless sudo for Claude, with a plan, an expiry and
# an audit. Decision 0013 (options B + D); user approved 2026-12-06.
#
# Install ONCE, after reading this file (root must own the copy that
# runs, so Claude cannot change it later):
#   sudo install -o root -g root -m 0755 claude-sudo-window.sh \
#        /usr/local/sbin/claude-sudo-window
#   sudo /usr/local/sbin/claude-sudo-window install
# Then, for each window (or gsu-run steps, v4):
#   sudo /usr/local/sbin/claude-sudo-window grant [MINUTES]   (default 5, max 60)
# Commands:
#   install  boot-cleanup unit (removes a leftover grant at boot)
#   grant [ACCOUNT] [MINUTES]  (v13, #292: ACCOUNT = a worker)
#   grant    show Claude's sudo plan, ask "yes", run the plan's gsu-run
#            steps (v4), then allow passwordless sudo for the user for
#            MINUTES (only if the plan has "$ sudo" lines), schedule
#            expiry + audit
#   expire   remove the grant now and audit (also run by the timer/boot)
#   status   is a window open, until when
#
# Safeguards:
# - The plan (~USER/.local/state/claude-setup/sudo-plan.md) is read AS
#   THE USER (a planted symlink cannot make root read a secret), cleaned
#   to printable ASCII, and that one copy is shown, archived, and the
#   only thing run: changing the file after it is shown changes nothing.
# - Plan lines, v4 (user request, claude-comms#7, 2026-12-08):
#     $ sudo CMD            Claude runs it in the window (audited)
#     $ gsu-run CMD         grant runs it as root after "yes"; output
#                           shown and saved to the log
#     $ gsu-run-private CMD same, output shown ONLY (e.g. a secret key)
#     $ gsu-totp TEXT       code from the phone typed at this terminal (#1241)
#     $ gsu-pause TEXT      show TEXT, wait for Enter (e.g. "copy it")
#   In order; the first failing step stops the rest and no window opens.
#   v6 (#70): "$ gsu-check CMD" + "$ gsu-if-ok CMD" / "$ gsu-if-fail
#   CMD" (gates), "$ gsu-limit N" (next step's limit, min). Claude may
#   read run.log live and stop a run with ~/.local/state/claude-setup/
#   gsu-stop (README).
#   v8 (#8): "$ gsu-important TEXT" = a warning box (not run).
#   v10 (#119): "$ gsu-user-action TEXT" = a step the user does
#   themselves (exact command; not run), shown as "YOUR TURN".
#   v11 (#107): "$ gsu-ask CMD" = like gsu-run, but CMD may ask the
#   user questions: it runs on the user's terminal through script(1);
#   only its OUTPUT is saved to run.log (never --log-in: typed
#   passwords would be saved).
#   v17 (#4137): a gsu-run-only run ends at once; its audit runs
#   detached (audit_bg), holding the run lock until it is written.
#   v16 (#3815): "$ gsu-ask-check CMD" = a gate (like gsu-check) that
#   reads the terminal like gsu-ask, with echo off: a pasted login
#   code reaches CMD but is never shown or saved to run.log.
#   v9 (#106 audit): "$ gsu-file NAME SHA256 PATH" pins a file: at
#   grant, before the plan is shown, PATH is read as the user into a
#   root-owned copy and its SHA256 checked (mismatch = plan refused).
#   Steps use "$GSU_FILES/NAME", so a later change to PATH runs
#   nothing new. Steps run in / with a clean environment (PATH, HOME,
#   LANG, GSU_FILES only).
#   Reboot: use "shutdown -r +1" (the audit must finish first).
#   The audit compares every command sudo logged in the window against
#   the plan's "$ sudo ..." lines and lists the gsu-run results.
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

VER=v18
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
# v8 (#8, user request 2026-12-09): "$ gsu-important TEXT" lines (what
# breaks, why, what the user must do) are shown in a "!!" box right
# before "Type yes" and again after a run that worked. Never run.
# v10 (#119): two kinds. gsu-important = for awareness (nothing to
# do); "$ gsu-user-action TEXT" = what the user must do themselves,
# exact commands. Both shown before yes and after a run that worked.
notes() {
  # $1 plan (inside root's private mktemp -d folder, v9: no guessable
  # sibling file in /tmp), $2 line kind, $3 box title
  grep "^\\\$ $2 " "$1" | sed "s/^\\\$ $2 //" > "$1.imp" || true
  [ -s "$1.imp" ] || { rm -f "$1.imp"; return 0; }
  echo; echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"; echo "!! $3"; echo "!!"
  while IFS= read -r t; do echo "!! $t"; done < "$1.imp"
  echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"; rm -f "$1.imp"
}
# before yes: what will happen / what you will do; after: do it now
notes_before() { notes "$1" gsu-important "IMPORTANT (read before yes)"
  notes "$1" gsu-user-action "AFTER THE RUN, YOU WILL DO:"; }
notes_after() { notes "$1" gsu-important "IMPORTANT"
  notes "$1" gsu-user-action "YOUR TURN (do this now)"; }

# --- totp begin (#1241, #249 part 5)
# "$ gsu-totp TEXT": before a boundary step the user types a code from
# the phone at THIS root terminal (plan: wiki/plans/totp-approval.md).
# One place for what counts as a boundary step (extended regex, matched
# against step lines: sudo, gsu-run, gsu-run-private, gsu-ask, gsu-check,
# gsu-if-ok, gsu-if-fail). A script pinned with gsu-file is not read:
# put its boundary in the plan text or add a gsu-totp line anyway.
TOTP_TRIGGERS='sudoers|visudo|claude-approve|authorized_keys|git push|gh (pr merge|repo|release|secret|api)|npm publish|twine upload|docker push|(^|[ /])secrets?([ /]|$)|(^|[ /])\.env([ ]|$)'
TOTP_LIB=/usr/local/libexec/claude-approve
TOTP_ETC=/etc/claude-approve
TOTP_VAR=/var/lib/claude-approve
# Test hooks: plain shell variables (never read from the environment,
# so a caller cannot weaken a root run): extra approve.py arguments.
TOTP_ARGS_GLOBAL=""; TOTP_ARGS_REQUEST=""; TOTP_ARGS_CONFIRM=""

# totp_unguarded PLAN: print the first boundary step that has no
# gsu-totp before it (a "$ sudo" line runs after all gsu steps, so
# any gsu-totp line guards it). Prints nothing when the plan is fine.
totp_unguarded() {
  TOTP_RE=$TOTP_TRIGGERS awk 'BEGIN { re = ENVIRON["TOTP_RE"] }
    /^\$ gsu-totp / { seen = 1; next }
    /^\$ (sudo|gsu-run|gsu-run-private|gsu-ask|gsu-ask-check|gsu-check|gsu-if-ok|gsu-if-fail) / && $0 ~ re {
      if ($2 == "sudo") { if (!late) late = $0 }
      else if (!seen) { print; found = 1; exit }
    }
    END { if (!found && late && !seen) print late }' "$1"
}

# totp_step LIB SECRET DIR ID TEXT: request, ask for the code on the
# terminal (hidden), consume the record. 0 only if all three work.
# Fails closed: no secret or tool = "TOTP not installed".
totp_step() {
  tl=$1; ts_=$2; td=$3; tid=$4; tx=$5
  if [ ! -f "$ts_" ] || [ ! -f "$tl/approve.py" ]; then
    echo "TOTP not installed (no $ts_ or $tl/approve.py): refused."; return 1
  fi
  # shellcheck disable=SC2086  # test hooks: words on purpose
  ap() { python3 -I "$tl/approve.py" --dir "$td" $TOTP_ARGS_GLOBAL "$@"; }
  # shellcheck disable=SC2086
  ap request --id "$tid" --text "$tx" $TOTP_ARGS_REQUEST >/dev/null || { echo "TOTP refused: no request."; return 1; }
  # shellcheck disable=SC2086
  ap confirm --id "$tid" --secret-file "$ts_" --state-file "$td/state" $TOTP_ARGS_CONFIRM \
    || { echo "TOTP refused: wrong or no code."; return 1; }
  ap check --id "$tid" --text "$tx" --consume || { echo "TOTP refused: no approval record."; return 1; }
  echo "TOTP code accepted."
}
# --- totp end

# --- pager (v15, #558) begin
# The plan opens in less, so the user starts at the top and pages
# down (no scrolling up on a phone). Only on a real terminal; pipes
# and tests get plain cat. Runs as root, so less is locked down:
# env -i drops LESS, LESSOPEN, LESSCLOSE, LESSKEY* and LESSSECURE_ALLOW
# from the caller; LESSSECURE=1 turns off shell, pipe, editor, :e,
# log file, lesskey and LESSOPEN; LESSHISTFILE=- writes no history
# (man less, SECURITY). -F quits at once if it fits one screen; -X
# leaves what was shown on screen. The prompt (-P) is the tip; no
# % ? : . \ in it (special in less prompts).
TIP="G=end space=page q=done then type yes"
can_page() {
  [ -t 0 ] && [ -t 1 ] || return 1
  # TERM comes from the caller: a plain name only (no paths)
  case ${TERM:-dumb} in dumb|unknown|*[!A-Za-z0-9._+-]*) return 1;; esac
  command -v less >/dev/null 2>&1
}
# $1 = a function that prints the text. Checked before the pipe:
# inside "X | less" stdin is the pipe, not the terminal.
page() {
  if can_page; then
    lp=$(command -v less)
    say "" "Tip: the plan opens in less." "$TIP"
    # less failing (e.g. no terminfo) must not stop grant (set -e)
    "$1" | env -i TERM="$TERM" LESSSECURE=1 LESSHISTFILE=- "$lp" -X -F -P"$TIP" ||
      { echo "(less failed; the plan as text:)"; "$1"; }
  else
    "$1"
  fi
}
# --- pager end

[ "$(id -u)" = 0 ] || fail "Run with sudo."
CMD=${1:-status}

# --- whose window ----------------------------------------------------
# The user is fixed at install time (file), not taken from the caller.
CONF=/etc/claude-sudo-window.conf
# v6 (#8 step 2): PLANUSER= names Claude's own account. Then plans,
# audits, the stop file and the log group are that user's, and no
# sudo is ever granted in a window (decision 0030: gsu runs only).
planuser() { sed -n 's/^PLANUSER=//p' "$CONF" 2>/dev/null | head -n 1; }

# v13: LOGROOT is root:root 711 (enter, no listing: workers cannot see
# each other's run names). The manager account (PLANUSER) gets list
# rights by one ACL, so its monitors can still list runs (#344). The
# ACL goes after chmod: chmod would reset the ACL mask. Missing
# setfacl: no listing for the manager, workers still locked out.
prepare_logroot() {
  mkdir -p "$LOGROOT"; chown root:root "$LOGROOT"; chmod 711 "$LOGROOT"
  setfacl -b "$LOGROOT" 2>/dev/null || :
  if [ -n "${1:-}" ]; then setfacl -m "u:$1:rx" "$LOGROOT" 2>/dev/null || :; fi
}
user_of() { p=$(planuser); [ -n "$p" ] && { echo "$p"; return; }
  sed -n 's/^USER=//p' "$CONF" 2>/dev/null | head -n 1; }

# v13 (#292, decision 0057): WORKERS= in the conf lists worker accounts
# (claude2 ...). Only root's conf names an account; a caller or a plan
# never can. A worker gets gsu-run steps only (no sudo, no window).
workers() { sed -n 's/^WORKERS=//p' "$CONF" 2>/dev/null | head -n 1; }
is_worker() { for w in $(workers); do [ "$w" = "$1" ] && return 0; done; return 1; }
valid_account() {
  printf '%s\n' "$1" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' && id -u "$1" >/dev/null 2>&1 \
    && [ "$(id -u "$1")" != 0 ] && [ "$1" != "$(sed -n 's/^USER=//p' "$CONF" | head -n 1)" ]
}

expire() {
  why=$1
  [ -e "$SUDOERS" ] || [ -e "$OPEN" ] || { echo "no window open"; return 0; }
  rm -f "$SUDOERS"
  ts=$(sed -n 's/^TS=//p' "$OPEN" 2>/dev/null); start=$(sed -n 's/^START=//p' "$OPEN" 2>/dev/null)
  rm -f "$MARK" "$OPEN"
  # 2. closed early or at boot: stop the pending expiry timer
  if [ -n "$ts" ]; then
    systemctl stop "claude-sudo-window-expire-$ts.timer" >/dev/null 2>&1 || :
  fi
  logger -t "$NAME" "window closed ($why); grant removed"
  [ -n "$ts" ] && audit "$ts" "$start" "$why"
  echo "window closed ($why)"
}

# As the user: root must never write into a folder the user owns (a
# planted symlink would let the user overwrite any file as root).
as_user() { runuser -u "$U" -- "$@"; }

# v6 (#70): STOP file (Claude may create it; root only tests that it
# exists) and per-step time limit. Default 10 min; "$ gsu-limit N"
# sets N minutes (1-120) for the next step only.
STOP_NAME=gsu-stop
stop_asked() { [ -e "$STOP" ] || [ -L "$STOP" ]; }

# run_one DIR PRIVATE CMD: run CMD as root in its own session (setsid:
# its process group can be killed as a whole), watch it every second.
# Normal output goes to DIR/run.log (Claude can read it live) and is
# shown with tail; private output goes to the screen only.
# Sets rc; why = "" | "stopped" | "time limit".
run_one() {
  why=""; log=$1/run.log; PRIV=$2; off=$(($(wc -c < "$log") + 1)); tp=""
  # v9: clean environment, cwd / (nothing from the caller's sudo)
  set -- "$1" "$2" "$3" env -i -C / PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    HOME=/root LANG=C.UTF-8 GSU_FILES="$1/files"
  # v11 (#107) ask: CMD gets a pty from script(1), which shows its
  # output and appends it to the log (-O; never -I/--log-in: typed
  # passwords would be saved). Input: the terminal copy on fd 4 (a
  # background job's stdin is /dev/null otherwise, POSIX).
  # v14 (#464, audit G1): step output reaches run.log only through
  # sed, which puts "| " in front of every line. No output line can
  # then start with "== ", so only gsu writes markers. Path: a fifo
  # (POSIX sh has no process substitution); fd 8 = its write end.
  fifo=$1/out.fifo; sp=""
  if [ "$PRIV" != yes ]; then
    rm -f "$fifo"; mkfifo "$fifo"
    sed -u 's/^/| /' < "$fifo" >> "$log" 9>&- & sp=$!
    exec 8> "$fifo"
  fi
  if [ "$PRIV" = ask ]; then set -- "$@" script -q -e -f -a -O /dev/fd/8 -c "$3"
  else set -- "$@" sh -c "$3"; fi
  shift 3
  # v13: 9>&- = a step (or a process it leaves behind) must not
  # inherit the run lock (fd 9), or it would block the next gsu run.
  if [ "$PRIV" = yes ]; then setsid "$@" < /dev/null 9>&- & pid=$!
  elif [ "$PRIV" = ask ]; then setsid "$@" <&4 9>&- & pid=$!
  else setsid "$@" < /dev/null >&8 2>&1 9>&- & pid=$!; fi
  if [ -n "$sp" ]; then
    exec 8>&-   # the step holds the only write end: EOF when it ends
    [ "$PRIV" = ask ] || { tail -c +"$off" -f --pid="$sp" "$log" 9>&- & tp=$!; }
  fi
  t=0
  while kill -0 "$pid" 2>/dev/null; do
    if stop_asked; then why=stopped; elif [ "$t" -ge "$lim" ]; then why="time limit"; fi
    if [ -n "$why" ]; then
      # external kill: dash's builtin (Ubuntu /bin/sh) did not kill
      # the group with "-- -PGID" (CI 2026-12-08, lesson 68)
      env kill -s TERM -- "-$pid" 2>/dev/null; sleep 2
      env kill -s KILL -- "-$pid" 2>/dev/null; break
    fi
    sleep 1; t=$((t + 1))
  done
  set +e; wait "$pid"; rc=$?
  # all output is in the log (and prefixed). #3781: a child that left
  # its session still holds the fifo, so sed gets no EOF: give sed (then
  # tail, which follows sed) 3 s after the step ends, then stop it.
  for w in "$sp" "$tp"; do
    [ -n "$w" ] || continue
    n=0; while [ "$n" -lt 3 ] && kill -0 "$w" 2>/dev/null; do sleep 1; n=$((n + 1)); done
    kill "$w" 2>/dev/null; wait "$w"
  done; set -e
  # output without a final newline must not swallow the next marker
  [ -z "$(tail -c1 "$log")" ] || echo >> "$log"
  [ -z "$why" ] || { [ "$rc" -ne 0 ] || rc=1; }
}

# run_steps DIR: the plan's gsu-* lines in order, as root. Saved
# output: DIR/run.log (private steps: only their command line).
# Gates (v6): "$ gsu-check CMD" runs CMD; its result picks which of the
# "$ gsu-if-ok CMD" / "$ gsu-if-fail CMD" lines after it run (one
# level). A failing check is not a failure. Returns 1 at the first
# failing step, 5 if Claude asked to stop.
run_steps() {
  i=0; ck=""; lim=600; own=""
  grep '^\$ gsu-\(run\|run-private\|ask\|ask-check\|pause\|check\|if-ok\|if-fail\|limit\|totp\) ' "$1/plan.md" > "$1/steps.txt" || true
  exec 4<&0   # v11: terminal input for gsu-ask steps (run_one)
  while IFS= read -r line <&3; do
    kind=${line#\$ }; kind=${kind%% *}; cmd=${line#\$ "$kind" }
    if [ "$kind" = gsu-limit ]; then lim=$((cmd * 60)); own=1; continue; fi
    i=$((i + 1))
    if stop_asked; then
      echo "== STOPPED by Claude before step $i" >> "$1/run.log"
      say "" "STOPPED (Claude asked) before step $i."; return 5
    fi
    case "$kind" in
      gsu-if-ok|gsu-if-fail)
        want=ok; [ "$kind" = gsu-if-fail ] && want=fail
        if [ "$ck" != "$want" ]; then
          echo "== step $i skipped (check was $ck): $cmd" >> "$1/run.log"
          # #964: the screen never repeats the command (a fallback that
          # says FAILED read as a failure); run.log above keeps it.
          [ "$want" = fail ] && want=fails
          say "" "step $i not needed (it runs only if the check $want)"; lim=600; own=""; continue
        fi ;;
    esac
    case "$kind" in
      gsu-pause)
        box "STEP $i: READ THIS" "$cmd"; say "Press Enter when done."
        read -r _ || true; echo "== step $i: pause shown: $cmd" >> "$1/run.log"; continue ;;
      gsu-totp) box "STEP $i: CODE NEEDED" "$cmd" "Type the 6-digit code of the" "Authenticator entry claude-setup" "(account approver)."
        echo "== step $i (gsu-totp): $cmd" >> "$1/run.log"
        why=""; rc=0
        totp_step "$TOTP_LIB" "$TOTP_ETC/secret" "$TOTP_VAR" "g${1##*/}-$i" "gsu run ${1##*/} step $i: $cmd" || rc=$?
        [ "$rc" -eq 0 ] || echo "== TOTP refused (step $i)" >> "$1/run.log" ;;
      gsu-run-private) box "STEP $i (output NOT saved):" "$cmd"
        echo "== step $i (private, output not saved): $cmd" >> "$1/run.log"
        run_one "$1" yes "$cmd" ;;
      gsu-ask) box "STEP $i ASKS YOU QUESTIONS:" "$cmd" "Type the answers here."
        # #231: an ask is short; 5 min unless gsu-limit said more.
        [ -n "$own" ] || lim=300
        echo "== step $i (gsu-ask, limit $((lim / 60)) min): $cmd" >> "$1/run.log"
        run_one "$1" ask "$cmd" ;;
      gsu-ask-check) box "STEP $i ASKS YOU (a check):" "$cmd" "Paste or type it here, then Enter" "(it is not shown or saved)."
        # #3815: echo off in the pty, so typed text never reaches the log
        echo "== step $i (gsu-ask-check): $cmd" >> "$1/run.log"
        run_one "$1" ask "stty -echo 2>/dev/null; $cmd" ;;
      *) box "STEP $i ($kind):" "$cmd"; echo "== step $i ($kind): $cmd" >> "$1/run.log"
        run_one "$1" no "$cmd" ;;
    esac
    lim=600; own=""
    echo "== step $i exit $rc${why:+ ($why)}" >> "$1/run.log"
    if [ "$why" = stopped ]; then say "" "STOPPED (Claude asked) during step $i."; return 5; fi
    if [ "$kind" = gsu-check ] || [ "$kind" = gsu-ask-check ]; then
      if [ "$rc" -eq 0 ]; then ck=ok; else ck=fail; fi
      say "" "check: $ck"; continue
    fi
    [ "$rc" -eq 0 ] || { say "" "STEP $i FAILED (exit $rc${why:+, $why}): $cmd"; return 1; }
  done 3< "$1/steps.txt"
  return 0
}

# step_words DIR: first word (no folder) of every command that ran:
# plan steps in run.log ("== step N (kind): CMD"; skipped steps
# are "== step N skipped", so not matched) and sudo commands.
step_words() {
  { sed -n 's/^== step [0-9]* ([^)]*): //p' "$1/run.log" 2>/dev/null
    cat "$1/sudo-commands.txt" 2>/dev/null
  } | awk '{print $1}' | sed 's|^.*/||' | sort -u
}

# explained_by FILE WORDS: print the command that explains a change
# to FILE, or fail. "sh -c ..." never explains anything. sudoers and
# authorized_keys are never explained: they always alert.
explained_by() {
  case "$1" in
    /etc/group|/etc/gshadow) w="groupadd groupmod groupdel useradd usermod userdel gpasswd" ;;
    /etc/passwd) w="useradd usermod userdel chsh chfn" ;;
    /etc/shadow) w="useradd usermod userdel passwd chpasswd chage" ;;
    *) return 1 ;;
  esac
  for x in $w; do grep -qxF "$x" "$2" && { echo "$x"; return 0; }; done
  return 1
}

# sysusers_explains FILE DIR (#2603): succeed if a step ran
# systemd-sysusers (directly, or a script that mentions it), the
# start-of-window copy DIR/before/NAME exists, nothing was removed
# or edited, and every added line names a group from a "g NAME" line
# in $SYSUSERS_D, with locked gshadow fields and a fresh GID. Anything else
# stays CHANGED. Symlinks never count. No env override: the caller's
# environment must not pick the folder the root audit trusts.
SYSUSERS_D=/etc/sysusers.d
sysusers_explains() {
  case "$1" in */group|*/gshadow) ;; *) return 1 ;; esac
  b=$2/before/${1##*/}
  [ -f "$b" ] && [ ! -L "$b" ] && [ -f "$1" ] && [ ! -L "$1" ] || return 1
  ran=""
  grep -qxF systemd-sysusers "$2/cmdwords.txt" 2>/dev/null && ran=1
  if [ -z "$ran" ]; then
    for c in $(sed -n 's/^== step [0-9]* ([^)]*): //p' "$2/run.log" 2>/dev/null | awk '{print $1}'); do
      [ -f "$c" ] && [ ! -L "$c" ] && grep -q systemd-sysusers "$c" && { ran=1; break; }
    done
  fi
  [ -n "$ran" ] || return 1
  [ -d "$SYSUSERS_D" ] && [ ! -L "$SYSUSERS_D" ] || return 1
  names=""
  for f in "$SYSUSERS_D"/*.conf; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    names="$names $(awk '$1=="g" && $2 ~ /^[A-Za-z0-9_-]+$/ {print $2}' "$f" | tr '\n' ' ')"
  done
  [ -n "$names" ] || return 1
  [ -z "$(grep -vxFf "$1" "$b")" ] || return 1
  added=$(grep -vxFf "$b" "$1")
  [ -n "$added" ] || return 1
  case "$1" in
    */gshadow)
      # field 2 locked, fields 3 (admins) and 4 (members) empty
      [ -z "$(printf '%s\n' "$added" | awk -F: 'NF != 4 || ($2 != "!" && $2 != "!*" && $2 != "*") || $3 != "" || $4 != ""')" ] || return 1 ;;
    *)
      # field 2 "x", GID a number above 0 that the before copy never uses
      used=$(awk -F: '{print $3}' "$b")
      printf '%s\n' "$added" | while IFS= read -r l; do
        g=$(printf '%s\n' "$l" | awk -F: 'NF == 4 && $2 == "x" && $3 ~ /^[0-9]+$/ && $3 + 0 > 0 && $4 == "" {print $3 + 0}')
        [ -n "$g" ] || { echo bad; continue; }
        printf '%s\n' "$used" | grep -qxF "$g" && echo bad
      done | grep -q . && return 1 ;;
  esac
  printf '%s\n' "$added" | while IFS= read -r l; do
    [ -n "${l%%:*}" ] || { echo bad; continue; }
    case " $names " in *" ${l%%:*} "*) ;; *) echo bad ;; esac
  done | grep -q . && return 1
  return 0
}

# planned_by_gsu_file FILE DIR (#279): succeed if FILE's sha256 is
# the one a "$ gsu-file NAME SHA256 PATH" line of the plan pinned,
# gsu's root-owned copy still has that hash, and a step that ran
# used $GSU_FILES/NAME. A different hash fails (stays CHANGED).
planned_by_gsu_file() {
  got=$(sha256sum "$1" 2>/dev/null | cut -d' ' -f1) || return 1
  [ -n "$got" ] || return 1
  grep '^\$ gsu-file ' "$2/plan.md" 2>/dev/null | while read -r _ _ n h _; do
    [ "$h" = "$got" ] || continue
    [ "$(sha256sum "$2/files/$n" 2>/dev/null | cut -d' ' -f1)" = "$got" ] || continue
    grep -Eq "^== step [0-9]+ \\([^)]*\\): .*GSU_FILES/$n([^A-Za-z0-9_.-]|\$)" "$2/run.log" 2>/dev/null && echo ok
  done | grep -q .
}

audit() {
  set +e   # an audit must finish even if one check fails
  ts=$1; start=$2; why=$3; D=$LOGROOT/$ts; A=$D/audit.md
  # v13: the account is the one root wrote at the grant, not plan text
  U=$(cat "$D/account" 2>/dev/null || true); [ -n "$U" ] || U=$(user_of)
  # every command sudo logged for the user since the grant
  # #316: runs as a worker user (claude2..claude9, via as-worker and
  # the router's sudoers.d/claude-as-* rules, allowed outside windows
  # too) are counted, not listed: busy workers logged 1565 subcommands
  # in one window. Runs as root or any other user are still listed.
  journalctl -q --no-pager -o cat --since "@$start" SYSLOG_IDENTIFIER=sudo 2>/dev/null \
    | grep "^ *$U : " | grep -v "COMMAND=$(command -v claude-sudo-window 2>/dev/null || echo /usr/local/sbin/claude-sudo-window)" \
    > "$D/sudo-lines.txt" || true
  # Only a line with exactly one "USER=" is a worker run: PWD and the
  # command are free text, so a folder named "x ; USER=claude2 ;" must
  # not hide a root command (it stays listed).
  wk='{ n = gsub(/USER=/, "&"); w = (n == 1 && / ; USER=claude[2-9] ; /) }'
  awk "$wk !w" "$D/sudo-lines.txt" | sed -n 's/.*COMMAND=//p' > "$D/sudo-commands.txt" || true
  workers=$(awk "$wk w" "$D/sudo-lines.txt" | grep -c 'COMMAND=' || true)
  # planned commands: "$ sudo CMD ARGS" lines, CMD resolved to its path
  # compare without the command's folder: sudo may log /bin/true for
  # /usr/bin/true (seen on this server's journal, 2026-12-06)
  base() { sed 's|^[^ ]*/||'; }
  sed -n 's/^\$ sudo //p' "$D/plan.md" | base > "$D/planned.txt"
  unplanned=$(base < "$D/sudo-commands.txt" | grep -vxF -f "$D/planned.txt" || true)
  {
    echo "# gsu run audit ($ts, closed: $why)"
    echo "account: $U"
    echo
    echo "## Commands run with sudo ($(wc -l < "$D/sudo-commands.txt"))"
    echo "    (not listed: ${workers:-0} worker runs, sudo -u claude2..9, #316)"
    sed 's/^/    /' "$D/sudo-commands.txt"
    echo
    if [ -n "$unplanned" ]; then echo "## NOT IN THE PLAN"; printf '%s\n' "$unplanned" | sed 's/^/    /'
    else echo "## All commands were in the plan"; fi
    echo
    if [ -s "$D/run.log" ]; then
      echo "## Run by gsu after your yes (gsu-run steps)"
      sed 's/^/    /' "$D/run.log"
      echo
    fi
    echo "## Files changed under /etc during the window"
    find /etc -xdev -newer "$D/start.stamp" 2>/dev/null | sed 's/^/    /' | head -n 100
    echo
    echo "## Sensitive files changed"
    # v10 (#99): a change is "planned" only if a command that ran
    # (plan step or sudo) is a known editor of that file. Anything
    # else stays CHANGED and raises the alert.
    step_words "$D" > "$D/cmdwords.txt"
    for f in /etc/passwd /etc/shadow /etc/group /etc/gshadow /etc/sudoers \
             "$(getent passwd root | cut -d: -f6)/.ssh/authorized_keys" \
             "$(getent passwd "$U" | cut -d: -f6)/.ssh/authorized_keys"; do
      [ -n "$(find "$f" -newer "$D/start.stamp" 2>/dev/null)" ] || continue
      if by=$(explained_by "$f" "$D/cmdwords.txt"); then
        echo "    changed (planned: $by): $f"
      elif sysusers_explains "$f" "$D"; then
        echo "    changed (planned: systemd-sysusers, groups from sysusers.d): $f"
      else echo "    CHANGED: $f"; fi
    done
    # #231 audit 840: a plain list of what exists, not a change.
    for f in /etc/sudoers.d/*; do
      [ -e "$f" ] || continue
      if [ -n "$(find "$f" -newer "$D/start.stamp" 2>/dev/null)" ]
      then if planned_by_gsu_file "$f" "$D"
        then echo "    changed (planned: gsu-file, sha OK): $f"
        else echo "    CHANGED: $f"; fi
      else echo "    present, unchanged: sudoers.d/${f##*/}"; fi
    done
    echo
    echo "## New setuid/setgid files"
    nice find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -newer "$D/start.stamp" 2>/dev/null | sed 's/^/    /'
    echo
    echo "## Plan as granted"
    echo
    cat "$D/plan.md"
  } > "$A"
  H=$(getent passwd "$U" | cut -d: -f6); S=$H/.local/state/claude-setup
  as_user mkdir -p "$S"
  if [ -n "$unplanned" ] || grep -q "CHANGED:" "$A"; then
    # shellcheck disable=SC2016  # $1 expands in the user's shell
    echo "$(date '+%F %T %Z'): gsu run $ts ($U): unplanned commands or sensitive changes. See $S/sudo-audit-latest.md" \
      | as_user sh -c 'cat > "$1"' _ "$S/ALERT-sudo-window"
  fi
  # one file per window, for the GitHub record (post-sudo-audits-to-github.sh)
  as_user mkdir -p "$S/sudo-audits"
  # shellcheck disable=SC2016  # $1 expands in the user's shell
  as_user sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$S/sudo-audits/$ts.md" < "$A"
  # written last: its presence means "audit finished"
  # shellcheck disable=SC2016  # $1 expands in the user's shell
  as_user sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$S/sudo-audit-latest.md" < "$A"
  # v13: a worker's run is also copied to the manager account (PLANUSER),
  # who reads every audit (decision 0052). The ALERT goes there too.
  M=$(planuser)
  if [ -n "$M" ] && [ "$M" != "$U" ] && id -u "$M" >/dev/null 2>&1; then
    MS=$(getent passwd "$M" | cut -d: -f6)/.local/state/claude-setup
    runuser -u "$M" -- mkdir -p "$MS/sudo-audits"
    # shellcheck disable=SC2016  # $1 expands in the manager's shell
    runuser -u "$M" -- sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$MS/sudo-audits/$ts-$U.md" < "$A"
    if [ -n "$unplanned" ] || grep -q "CHANGED:" "$A"; then
      # shellcheck disable=SC2016  # $1 expands in the manager's shell
      echo "$(date '+%F %T %Z'): gsu run $ts by $U: unplanned commands or sensitive changes. See $MS/sudo-audits/$ts-$U.md" \
        | runuser -u "$M" -- sh -c 'cat > "$1"' _ "$MS/ALERT-sudo-window"
    fi
  fi
  logger -t "$NAME" "audit written: $A (unplanned: $(printf '%s' "$unplanned" | grep -c . || true))"
}

# #4137: the gsu run ends at once; its audit (about 60 s: the setuid
# scan is the main cost, RCA 0059) runs detached. The child keeps fd 9
# (the run lock), so the next grant waits for it. The marker file tells
# that wait the lock is an audit, not a live run.
audit_bg() {
  : > "$LOGROOT/audit-running"
  ( trap '' HUP; exec < /dev/null > /dev/null 2>&1
    audit "$@"; rm -f "$LOGROOT/audit-running" ) &
}

# --- gsu session (v18, #4779) begin
# A gsu run outlives a dropped SSH client (RCA 0192: a phone link
# closed at the login-code step). On a terminal, grant re-runs itself
# inside a root-owned tmux session; if that session is live, running
# gsu again reattaches to it instead of "plan already ran". Only the
# same user may reattach. No terminal, no tmux, or GSU_NO_SESSION set:
# nothing changes (the run stays in the caller's session).
# $1 = dir for socket + state, $2 = owner, rest = the command to run.
session_wrap() {
  sd=$1; owner=$2; shift 2
  [ -z "${GSU_IN_SESSION:-}" ] && [ -z "${GSU_NO_SESSION:-}" ] || return 0
  [ -t 0 ] && [ -t 1 ] && command -v tmux >/dev/null 2>&1 || return 0
  sock=$sd/tmux.sock
  if tmux -S "$sock" has-session -t gsu 2>/dev/null; then
    [ "$(cat "$sd/session-owner" 2>/dev/null)" = "$owner" ] \
      || fail "A gsu run is live for another user."
    say "A gsu run is live: reattaching."
    tmux -S "$sock" attach -t gsu || :
  else
    rm -f "$sd/session-rc"; printf '%s\n' "$owner" > "$sd/session-owner"
    chmod 600 "$sd/session-owner"
    tmux -S "$sock" -f /dev/null new-session -s gsu env GSU_IN_SESSION=1 \
      sh -c '"$@"; echo $? > "$0"' "$sd/session-rc" "$@" || :
  fi
  if tmux -S "$sock" has-session -t gsu 2>/dev/null; then
    box "gsu run still live." "Run gsu again to reattach."; exit 0
  fi
  rc=$(cat "$sd/session-rc" 2>/dev/null) || rc=1
  exit "${rc:-1}"
}
# --- gsu session end

case "$CMD" in
  install)
    U=${SUDO_USER:-}
    if [ -z "$U" ] || [ "$U" = root ]; then
      fail "Run as: sudo $NAME install" "(from your normal user)."
    fi
    PU=${2:-}   # optional: Claude's own account (#8)
    shift; [ $# -eq 0 ] || shift   # v13: the rest are worker accounts (#292)
    for w in "$@"; do
      [ -n "$PU" ] || fail "Workers need Claude's own account first:" "install PLANUSER WORKER..."
      printf '%s\n' "$w" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' || fail "Bad user name: $w"
      id -u "$w" >/dev/null 2>&1 || fail "No such user: $w"
      if [ "$(id -u "$w")" = 0 ] || [ "$w" = "$U" ] || [ "$w" = "$PU" ]; then fail "A worker must not be" "root, $U or $PU."; fi
    done
    if [ -n "$PU" ]; then
      printf '%s\n' "$PU" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' || fail "Bad user name: $PU"
      id -u "$PU" >/dev/null 2>&1 || fail "No such user: $PU"
      if [ "$(id -u "$PU")" = 0 ] || [ "$PU" = "$U" ]; then fail "Claude's user must not be" "root or $U."; fi
    fi
    { echo "USER=$U"; [ -z "$PU" ] || echo "PLANUSER=$PU"
      [ $# -eq 0 ] || echo "WORKERS=$*"; } > "$CONF"; chmod 644 "$CONF"
    # v13: 711 = enter, no listing; only run dirs carry an account group
    prepare_logroot "$PU"
    cat > "$UNIT" <<UNITEOF
[Unit]
Description=Remove a leftover Claude gsu run at boot (and audit it)
After=local-fs.target systemd-journald.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/$NAME expire boot

[Install]
WantedBy=multi-user.target
UNITEOF
    systemctl daemon-reload; systemctl enable "$(basename "$UNIT")" >/dev/null 2>&1
    box "INSTALLED $VER" "user: $U" "Claude's user: ${PU:-(same)}" "workers: ${*:-(none)}" "boot cleanup: $(systemctl is-enabled "$(basename "$UNIT")")"
    ;;
  grant)
    U=$(user_of); [ -n "$U" ] || fail "Not installed. Run:" "sudo $NAME install"
    prepare_logroot "$(planuser)"
    session_wrap "$LOGROOT" "${SUDO_USER:-root}" "$0" "$@"
    # v13 (#292): grant [ACCOUNT] [MINUTES]. A number is never an
    # account name, so the two forms cannot be mixed up.
    case "${2:-}" in
      ''|[0-9]*) ;;
      *) if ! { valid_account "$2" && { is_worker "$2" || [ "$2" = "$(planuser)" ]; }; }; then
           fail "Unknown account: $2" "(not PLANUSER or in WORKERS= of $CONF)"
         fi
         U=$2; shift ;;
    esac
    MIN=${2:-5}
    case "$MIN" in [1-9]|[1-5][0-9]|60) ;; *) fail "MINUTES must be 1-60.";; esac
    [ ! -e "$SUDOERS" ] || fail "A window is already open." "sudo $NAME status"
    # v13: one run at a time (plan, yes, steps, audit). flock dies with
    # the process, so a crash leaves no stale lock.
    prepare_logroot "$(planuser)"
    exec 9>"$LOGROOT/lock"; chmod 600 "$LOGROOT/lock"
    # #4137: a detached audit of the last run holds the lock: wait for it
    flock -n 9 || { [ -e "$LOGROOT/audit-running" ] && flock -w 120 9; } \
      || fail "Another gsu run is in progress." "Wait for it, then try again."
    H=$(getent passwd "$U" | cut -d: -f6); PLAN=$H/.local/state/claude-setup/sudo-plan.md
    # One copy, read as the user, printable ASCII only (a plan must not
    # hide text with control codes). It is what is shown AND what runs.
    W=$(mktemp -d); P=$W/plan; trap 'rm -rf "$W"' EXIT
    # v7 (#77): plans stack. sudo-plan.md plus every sudo-plans/*.md, read
    # as the user, joined into this one copy (one "yes", run in order).
    # shellcheck disable=SC2016  # $1/$f expand in the user's shell
    as_user sh -c '[ -f "$1" ] && cat "$1"; for f in "$2"/*.md; do [ -f "$f" ] || continue
      printf "\n=== stacked plan: %s ===\n" "${f##*/}"; cat "$f"; done' _ "$PLAN" "${PLAN%/*}/sudo-plans" 2>/dev/null \
      | tr -cd '\11\12\40-\176' > "$P" || true
    [ -s "$P" ] || fail "No sudo plan from Claude:" "$PLAN"
    nsudo=$(grep -c '^\$ sudo ' "$P" || true)
    { [ -z "$(planuser)" ] && ! is_worker "$U"; } || [ "$nsudo" -eq 0 ] || fail "Claude's own user gets no" "sudo (decision 0030, gsu runs only):" "plan must use gsu-run lines."
    nrun=$(grep -c '^\$ gsu-\(run\|run-private\|ask\|ask-check\|check\|if-ok\|if-fail\|totp\) ' "$P" || true)
    bad=$(totp_unguarded "$P")
    [ -z "$bad" ] || fail "Plan refused: boundary step with" "no '\$ gsu-totp TEXT' line before it" "(wiki/plans/totp-approval.md):" "$bad"
    # v6: gsu-limit must be a plain number 1-120 (it reaches shell
    # arithmetic); gsu-if-* needs a gsu-check above it.
    bad=$(grep '^\$ gsu-limit ' "$P" | grep -vE '^\$ gsu-limit ([1-9]|[1-9][0-9]|1[01][0-9]|120)$' || true)
    [ -z "$bad" ] || fail "Bad gsu-limit line (1-120 min):" "$bad"
    first_if=$(grep -n '^\$ gsu-if-\(ok\|fail\) ' "$P" | head -n 1 | cut -d: -f1)
    first_ck=$(grep -n '^\$ gsu-\(ask-\)\{0,1\}check ' "$P" | head -n 1 | cut -d: -f1)
    [ -z "$first_if" ] || { [ -n "$first_ck" ] && [ "$first_ck" -lt "$first_if" ]; } \
      || fail "gsu-if-ok/gsu-if-fail needs" "a gsu-check line above it."
    [ "$nsudo" -gt 0 ] || [ "$nrun" -gt 0 ] || fail "The plan lists no" "'\$ sudo ...' or" "'\$ gsu-run ...' lines."
    # v5: a plan runs once (lesson 65). Its hash is recorded at "yes";
    # the same plan again is refused, even if a step failed last time.
    USED=$LOGROOT/used-plans
    h=$(sha256sum "$P" | cut -d' ' -f1)
    # v13: a row is "HASH TS ACCOUNT". The same plan text from another
    # account is a different run; an old row with no account blocks all.
    seen() { [ -f "$USED" ] && awk -v h="$h" -v u="$U" '$1 == h && (NF < 3 || $3 == u) { f = 1 } END { exit !f }' "$USED"; }
    if seen; then
      when=$(awk -v h="$h" '$1 == h { t = $2 } END { print t }' "$USED")
      fail "This plan already ran" "(window $when)." "Ask Claude for a new plan."
    fi
    # v9 (#106): pin each "$ gsu-file NAME SHA256 PATH" now, before
    # the plan is shown: the copy that is checked is the one that runs.
    mkdir "$W/files"; fl=""
    grep '^\$ gsu-file' "$P" > "$W/filelines" || true
    while IFS= read -r line; do
      set -f   # split on spaces on purpose, no globbing
      # shellcheck disable=SC2086
      set -- $line
      set +f
      shift  # drop the leading "$": now gsu-file NAME SHA256 PATH
      okl=no
      if [ $# -eq 4 ] && printf '%s\n' "$2" | grep -qxE '[A-Za-z0-9._-]{1,64}' \
        && printf '%s\n' "$3" | grep -qxE '[0-9a-f]{64}'; then
        case $4 in /*) okl=yes;; esac
      fi
      [ "$okl" = yes ] || fail "Bad gsu-file line:" "$line" "(NAME SHA256 /PATH)"
      [ ! -e "$W/files/$2" ] || fail "gsu-file name used twice: $2"
      # read as the user (a planted link cannot reach root-only files);
      # at most 10 MB
      as_user cat -- "$4" 2>/dev/null | head -c 10485761 > "$W/files/$2" || true
      [ "$(wc -c < "$W/files/$2")" -le 10485760 ] || fail "gsu-file $2: over 10 MB."
      got=$(sha256sum "$W/files/$2" | cut -d' ' -f1)
      [ "$got" = "$3" ] || fail "gsu-file $2: hash does not match." "wanted $3" "got    $got" "(file: $4)"
      fl="$fl
 file $2: sha256 OK, $(wc -c < "$W/files/$2") bytes"
    done < "$W/filelines"
    # v15 (#558): box, plan and pinned files open in less (page)
    plan_text() {
      box "CLAUDE'S SUDO PLAN" "account: $U" "(read it all; only these" "commands should run)"
      cat "$P"
      [ -z "$fl" ] || { echo; echo "Pinned files (steps use \$GSU_FILES/NAME):$fl"; }
    }
    page plan_text
    q="Open a $MIN-minute window for $U?"
    [ "$nrun" -gt 0 ] && q="Run the $nrun gsu-run step(s) as root"
    [ "$nrun" -gt 0 ] && [ "$nsudo" -gt 0 ] && q="$q, then open a $MIN-minute window for $U?"
    [ "$nrun" -gt 0 ] && [ "$nsudo" -eq 0 ] && q="$q (no window: the plan has no \$ sudo lines)?"
    notes_before "$P"
    # #3450: a gsu-totp step needs the phone: say so before yes
    if grep -q '^\$ gsu-totp ' "$P"; then
      box "USER ACTION REQUIRED" "This plan asks for a code." "Open the Authenticator app and find" "the entry claude-setup (account" "approver)."
    fi
    say "" "$LINE" "$q" "Type yes:"
    read -r ans || ans=""
    # v6: a stop file left from before must not stop this run
    STOP=$H/.local/state/claude-setup/$STOP_NAME; as_user rm -f "$STOP"
    [ "$ans" = yes ] || { box "Stopped. Nothing changed."; exit 3; }
    # #2671: never reuse a run dir: plain mkdir, new second on a clash
    D=""
    for _try in 1 2 3 4 5; do
      ts=$(date +%Y%m%d-%H%M%S); start=$(date +%s)
      if mkdir "$LOGROOT/$ts" 2>/dev/null; then D=$LOGROOT/$ts; break; fi
      sleep 1
    done
    [ -n "$D" ] || { box "Stopped: no free run dir after 5 tries. No grant."; exit 1; }
    # v6: Claude's group may READ the log live (watch), never write:
    # dirs root-owned 750 root:GROUP, files root-owned. used-plans: 600.
    # v13: the log root stays root:root 711 (set above); the account's
    # group is on its own run dir only, so a worker reads only its run.
    G=$(id -gn "$U")
    chgrp "$G" "$D"; chmod 750 "$D"; cp "$P" "$D/plan.md"; touch "$D/start.stamp" "$D/run.log"
    # #2603: start copies of the group files, so the audit can see what was added
    mkdir -m 700 "$D/before"; cp /etc/group /etc/gshadow "$D/before/" 2>/dev/null
    echo "$U" > "$D/account"; chmod 644 "$D/account"
    chmod 644 "$D/plan.md" "$D/run.log"
    cp -r "$W/files" "$D/files"; chgrp "$G" "$D/files"; chmod 750 "$D/files"
    find "$D/files" -type f -exec chmod 644 {} +
    echo "$h $ts $U" >> "$USED"; chmod 600 "$USED"
    # v13: the manager account (PLANUSER) may read a worker's run dir
    # (one ACL per run dir, not a shared group: workers must not read
    # each other's plans). Missing setfacl: the audit copy still goes.
    M=$(planuser)
    if [ -n "$M" ] && [ "$M" != "$U" ]; then
      setfacl -m "u:$M:rX" "$D" "$D/files" 2>/dev/null || :
    fi
    if [ "$nrun" -gt 0 ]; then
      logger -t "$NAME" "gsu-run: $nrun step(s) for $U, plan $D/plan.md"
      src=0; run_steps "$D" || src=$?
      if [ "$src" -eq 5 ]; then
        logger -t "$NAME" "gsu-run: stopped by Claude; rest skipped, no window"
        audit_bg "$ts" "$start" "stopped by Claude"
        box "STOPPED (Claude asked)." "The rest was skipped;" "no window was opened." "audit runs in the background;" "see audit.md"
        exit 5
      elif [ "$src" -ne 0 ]; then
        logger -t "$NAME" "gsu-run: a step failed; rest skipped, no window"
        w="gsu-run step failed"; grep -q '^== TOTP refused' "$D/run.log" && w="TOTP refused"
        audit_bg "$ts" "$start" "$w"
        box "A STEP FAILED (above)." "The rest was skipped;" "no window was opened." "audit runs in the background;" "see audit.md"
        exit 4
      fi
      if [ "$nsudo" -eq 0 ]; then
        audit_bg "$ts" "$start" "gsu-run only"
        box "ALL $nrun STEP(S) DONE." "audit runs in the background;" "see audit.md"
        notes_after "$P"
        exit 0
      fi
    fi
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
    notes_after "$P"
    ;;
  expire) expire "${2:-manual}" ;;
  status)
    if [ -e "$OPEN" ]; then end=$(sed -n 's/^END=//p' "$OPEN"); echo "window OPEN until $(date -d "@$end" '+%H:%M:%S') ($(( (end - $(date +%s)) / 60 )) min left)"
    else echo "no window open"; fi ;;
  *) fail "Usage: $NAME install|grant [MIN]|expire|status" ;;
esac
