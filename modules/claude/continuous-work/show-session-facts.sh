#!/bin/sh
# SessionStart hook: tells Claude the facts that change between sessions.
# Rules that never change belong in CLAUDE.md, not here.
# Claude Code adds this script's output to Claude's context (plain stdout,
# max 10,000 characters). Source: https://code.claude.com/docs/en/hooks
# (SessionStart; read 2026-12-06). Kept cheap: no dnf (memory-heavy).
# Env: PROJECT_DIR (default: $CLAUDE_PROJECT_DIR, set by Claude Code, else $PWD), SNAPSHOT_LOG.
# #1833: a `claude -p` helper run (claim judge, reviewers, digests) under
# this user runs this hook too. It must not show or archive handoff.md,
# session-state.md or maintenance-result.md (the next work session needs
# them), and it does not need the facts (~15k tokens per judge run). So:
# first claude ancestor started with -p/--print (like keep-working-on-stop.py
# headless(), #84) -> print nothing, change nothing. A -p run that IS a work
# session (route-start workers, the #1728 runner) sets CLAUDE_WORK_SESSION=1
# and gets the facts as before. Env (tests): SESSION_HEADLESS (1/0 = force).
if [ "${CLAUDE_WORK_SESSION:-}" != 1 ]; then
  case "${SESSION_HEADLESS:-}" in
    1) exit 0 ;;
    0) ;;
    *) python3 -I -c '
import os, sys
try:
    pid = os.getppid()
    for _ in range(8):
        if pid <= 1:
            break
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            argv = f.read().decode(errors="replace").split("\0")
        if any(os.path.basename(a) == "claude" for a in argv[:2]):
            sys.exit(0 if ("-p" in argv or "--print" in argv) else 1)
        with open(f"/proc/{pid}/stat") as f:
            pid = int(f.read().rsplit(")", 1)[1].split()[1])
except (OSError, ValueError, IndexError):
    pass
sys.exit(1)' 2>/dev/null && exit 0 ;;
  esac
fi
P=${PROJECT_DIR:-${CLAUDE_PROJECT_DIR:-$PWD}}
SNAP=${SNAPSHOT_LOG:-$HOME/.cache/claude-setup/config-snapshot.log}

echo "SESSION FACTS ($(date '+%Y-%m-%d %H:%M %Z'))"
echo "- Mode: assume the user is away; keep working until interrupted."
# #4988 (RCA 0238): the watch list comes right after the mode line, inside
# the first 1.5 KB (the harness shows a 2 KB preview): due first, 8 lines max.
WL=$(timeout 5 python3 -I "$P/tools/manager-watch" list --short 2>/dev/null | cut -c1-140)
if [ -n "$WL" ]; then
  echo "- WATCH LIST (due first; tools/manager-watch check ID):"
  printf '%s\n' "$WL" | sed 's/^/  /'
fi
# #4832: resume point first: the four fixed handoff fields (task, open ask,
# last finding, next command), written at compaction by precompact-save-state.py.
# Refused (not shown) unless all four are filled: handoff_schema.py --check.
HFF=${HANDOFF_FIELDS_FILE:-${STATE_DIR:-$HOME/.local/state/claude-setup}/handoff-fields.md}
if [ -s "$HFF" ] && python3 -I "$(dirname "$0")/../../runner/handoff_schema.py" --check "$HFF" >/dev/null 2>&1; then
  echo "- RESUME HERE (last handoff, $(sed -n 's/^written: //p' "$HFF" | head -1); pick up exactly here):"
  # #4988: the open ask is capped at 300 chars; the file has the rest
  grep -v '^written:' "$HFF" | head -c 3000 | awk -v f="$HFF" '/^open ask:/ && length($0) > 300 { $0 = substr($0, 1, 300) " ... (full text: " f ")" } { print }' | sed 's/^/    /'
fi
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
# Weekly usage pace (#783, decision 0083): one line + the mode's rule.
# Env (tests): PACE_CMD (empty = off).
PC=${PACE_CMD-$P/tools/usage-pace}
if [ -n "$PC" ] && pl=$(timeout 5 "$PC" 2>/dev/null) && [ -n "$pl" ]; then
  wk=$(printf '%s' "$pl" | sed -n 's/.*weekly=\([^ ]*\).*/\1/p')
  el=$(printf '%s' "$pl" | sed -n 's/.*elapsed=\([^ ]*\).*/\1/p')
  case "$pl" in *stale*) ex=", data stale" ;; *missing*) ex=", no data" ;; *) ex="" ;; esac
  echo "- Usage pace: ${pl%% *} (weekly $wk, week $el gone$ex)"
  case "${pl%% *}" in
    triage) echo "  Rule: secretary items, merges and FLAGs only; no deep reviews, reflections or own cards; stop when those are empty." ;;
    lean) echo "  Rule: near the weekly limit: no subagents, no research, no optional model runs; reviews stay, give heavy work to workers." ;;
    *) echo "  Rule: normal work." ;;
  esac
fi
# #1902: gsu stacks sudo-plan.md and every sudo-plans/*.md into one
# batch; a plan left over for a day joins (and can break) the next run.
for f in "$ST/sudo-plan.md" "$ST"/sudo-plans/*.md; do
  [ -f "$f" ] && [ -n "$(find "$f" -mmin +1440 2>/dev/null)" ] || continue
  echo "- stale staged plan: $f, $(( ($(date +%s) - $(stat -c %Y "$f")) / 3600 )) h old (gsu runs it in the next batch; remove it if not wanted)"
done
# Swap/RAM low in the last hour (#896): who used the memory.
# Env (tests): MEMHOGS_CMD (empty = off).
MH=${MEMHOGS_CMD-$P/tools/log-memory-hogs}
if [ -n "$MH" ] && mf=$(timeout 5 python3 -I "$MH" --fact 2>/dev/null) && [ -n "$mf" ]; then
  echo "- $mf"
fi
# Hand-work count (#4688, RCA 0165): the daily clock job
# write-hand-chores-fact saves one line; shown while under 36 h old,
# marked stale after that (a dead job must not look like a quiet day).
HF=$ST/hand-chores.fact
if [ -s "$HF" ]; then
  if [ -n "$(find "$HF" -mmin +2160 2>/dev/null)" ]; then
    echo "- $(head -n 1 "$HF") (STALE: over 36 h old, write-hand-chores-fact not running?)"
  else
    echo "- $(head -n 1 "$HF")"
  fi
fi
# Chore agents (#4833, part of #1728): one health line per kind, written
# by tools/chore-agent itself; a dead timer shows as STALE.
# Env (tests): CHORE_FACTS_CMD (empty = off).
CF=${CHORE_FACTS_CMD-python3 -I $P/tools/chore-agent --facts}
if [ -n "$CF" ] && cfl=$(timeout 5 $CF 2>/dev/null) && [ -n "$cfl" ]; then
  printf '%s\n' "$cfl" | sed 's/^/- /'
fi
# Count context compactions in this session (card #37): the Stop hook
# suggests a fresh restart at the next logical break once it is >= 1.
# Hook input (stdin JSON) has "source": startup|resume|clear|compact.
src=""; sid=""
if [ ! -t 0 ]; then
  inp=$(timeout 2 cat 2>/dev/null)
  sid=$(printf '%s' "$inp" | grep -o '"session_id" *: *"[^"]*"' | head -n 1 | sed 's/.*: *"//; s/"$//' | cut -c1-8)
  src=$(printf '%s' "$inp" | grep -o '"source" *: *"[a-z]*"' | grep -o '[a-z]*"$' | tr -d '"')
fi
mkdir -p "$ST"
# #4744: the count per session id (the Stop hook reads it); the global file stays
if [ -n "$sid" ]; then
  mkdir -p "$ST/compactions.d"
  case "$src" in
    startup|clear) echo 0 > "$ST/compactions.d/$sid" ;;
    compact) echo $(( $(cat "$ST/compactions.d/$sid" 2>/dev/null || echo 0) + 1 )) > "$ST/compactions.d/$sid" ;;
  esac
fi
case "$src" in
  startup|clear) echo 0 > "$ST/compactions"
    # #712: a task line from before this session is not today's work
    STATE_DIR="$ST" python3 -I "$(dirname "$0")/record-claude-status.py" --session-start 2>/dev/null || : ;;
  compact) echo $(( $(cat "$ST/compactions" 2>/dev/null || echo 0) + 1 )) > "$ST/compactions" ;;
esac
# #4745: compactions per session-hour (token monitor, dl-dad06338).
# session-start = epoch of the last startup/clear; no line before one exists.
[ "$src" = startup ] || [ "$src" = clear ] && date +%s > "$ST/session-start"
if [ -s "$ST/session-start" ]; then
  sh_=$(( $(date +%s) - $(cat "$ST/session-start") ))
  cn=$(cat "$ST/compactions" 2>/dev/null || echo 0)
  echo "- Compactions per session-hour: $(awk -v c="$cn" -v s="$sh_" 'BEGIN { printf "%.1f", (s < 360 ? c / 0.1 : c * 3600 / s) }') ($cn in $(( sh_ / 60 )) min)"
fi
[ -e "$ST/restart-wanted" ] && echo "- Restart wanted: $(head -c 120 "$ST/restart-wanted")"
# #4783: ask gate proof signal: blocked asks to the user in the last 24 h.
if [ -s "$ST/ask-gate-blocks.jsonl" ]; then
  echo "- Ask gate blocks (24 h): $(awk -v c=$(( $(date +%s) - 86400 )) -F'"ts": ' '{ split($2, a, ","); if (a[1] + 0 >= c) n++ } END { print n + 0 }' "$ST/ask-gate-blocks.jsonl")"
fi
# Assign cards waiting on the manager (#4210, RCA 0072): an open card
# labelled assign-of-N (or the retired worker label) AND manager was unlabelled by the router and
# nothing else shows it. First idle-worker block. Reads the board's
# saved copy (BOARD_CARDS_CACHE, no gh); no line when none.
PCC=${BOARD_CARDS_CACHE:-${GH_LIMIT_DIR:-$HOME/.local/state/claude-setup/gh-limit}/cards-v2.json}
[ -f "$PCC" ] && timeout 5 python3 -I -c '
import json, sys
ref = set()  # cards with a refused DONE ALREADY row (#4273)
fl = set()   # cards whose newest flag/answer row is a flag (#4587)
try:
    for ln in open(sys.argv[2]):
        try:
            r = json.loads(ln)
            n = int(r.get("card"))
        except (ValueError, TypeError, AttributeError):
            continue
        k = r.get("kind")
        if k == "done" and r.get("refused"):
            ref.add(n)
        elif k == "answer":
            fl.discard(n)
        elif k == "flag":
            fl.add(n)
except OSError:
    pass
for c in json.load(open(sys.argv[1])).get("items") or []:
    labs = c.get("labels") or []
    if (c.get("state") == "OPEN" and c.get("number") and "manager" in labs
            and "blocked" not in labs
            and any(str(l).startswith(("assign-of-", "pin-of-")) for l in labs)):  # retired-ok
        # #4273: only Queued or Now cards; Verify, Pending approval and
        # Waiting on user are waiting on someone else, not stuck
        if c.get("status") not in ("Queued", "Now"):
            continue
        if c.get("status") == "Queued" and c["number"] in ref:
            print("- assign card #%d: done claim refused: board verify %d" % (c["number"], c["number"]))
        elif c["number"] in fl:
            print("- assign card #%d: worker flag unanswered: read it, then tools/answer-flag %d TEXT or tools/board block %d WHY" % ((c["number"],) * 3))
        else:
            print("- assign card #%d waits on manager: tools/route-act relabel %d" % (c["number"], c["number"]))
' "$PCC" "${ROUTE_FLAGS:-$ST/worker-flags.jsonl}" 2>/dev/null | head -n 10
# #4685: refused DONE ALREADY rows nobody answered for 30+ min (every one, not
# only the new ones: a restarted session lost the one-time Stop-hook list).
ROUTE_FLAGS=${ROUTE_FLAGS:-$ST/worker-flags.jsonl} STATE_DIR="$ST" timeout 5 python3 -I -c '
import importlib.util, sys
sp = importlib.util.spec_from_file_location("kw", sys.argv[1])
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
for r in m.stale_refused_done(None)[:10]:
    print("- refused DONE ALREADY on #%s unanswered: tools/recheck-refused-done, or tools/answer-flag %s --done REASON --test FILE" % ((r.get("card"),) * 2))
' "$(dirname "$0")/keep-working-on-stop.py" 2>/dev/null
# #4292: a card a worker is assigned to (STATE_DIR/ASSIGN/WORKER) that still
# has the manager label (assign-worker removes it; a later writer may add it).
[ -f "$PCC" ] && [ -d "$ST/ASSIGN" ] && timeout 5 python3 -I -c '
import json, os, sys
asg = {}
for w in os.listdir(sys.argv[2]):
    try:
        asg[int(open(os.path.join(sys.argv[2], w)).read().strip())] = w
    except (OSError, ValueError):
        pass
for c in json.load(open(sys.argv[1])).get("items") or []:
    if c.get("state") == "OPEN" and c.get("number") in asg and "manager" in (c.get("labels") or []):
        print("- assigned card #%d has the manager label: tools/route-act relabel %d" % (c["number"], c["number"]))
' "$PCC" "$ST/ASSIGN" 2>/dev/null | head -n 10
# #4454: assignments board, one line per worker (tools/assignments-board).
# Env (tests): BOARD_TOOL (empty = off).
AB=${BOARD_TOOL-$P/tools/assignments-board}
if [ -n "$AB" ] && [ -x "$AB" ] && bl=$(timeout 10 "$AB" 2>/dev/null) && [ -n "$bl" ]; then
  echo "- Assignments board (worker, assign, card, state):"
  printf '%s\n' "$bl" | head -n 12 | sed 's/^/  /'
fi
# Fleet busy share (#1484, from #1420): idle workers are the
# manager's first job. Cached 10 min (remote ssh reads are slow), 20 s
# limit; a failure is cached too and shown as unreadable, never 0.
# Env (tests): FLEET_BUSY_CMD (empty = off).
FB=${FLEET_BUSY_CMD-$P/tools/measure-worker-busy}
if [ -n "$FB" ]; then
  FC=$ST/fleet-busy.cache
  if [ -z "$(find "$FC" -mmin -10 2>/dev/null)" ]; then
    if r=$(timeout 20 "$FB" --hours 3 --json --causes 2>&1); then :
    else r="ERR $(printf '%s' "$r" | tail -n 1 | grep . || echo "no answer in 20 s")"; fi
    printf '%s\n' "$r" > "$FC.tmp" && mv -f "$FC.tmp" "$FC"
  fi
  python3 -I "$(dirname "$0")/fleet-busy-fact.py" "$FC" 2>/dev/null \
    || echo "- Fleet busy: unreadable (formatter failed)"
fi
# Group watch (#2820, part of #1728): one line from deadman-check --status
# (lines NAME MINUTES STATE). No line when there is no peers file, the
# command fails or takes over 3 s. At most 6 peers, then "+N more". No gh.
# Env (tests): GROUP_STATUS_CMD (empty = off).
PSC=${GROUP_STATUS_CMD-$P/modules/deadman/deadman-check --status}
# shellcheck disable=SC2086
if [ -n "$PSC" ] && ps=$(timeout 3 $PSC 2>/dev/null) && [ -n "$ps" ]; then
  printf '%s\n' "$ps" | awk 'NF >= 3 {
    n++; if (n > 6) next
    s = ($3 == "late") ? $1 " late " $2 "m" : (($3 == "never") ? $1 " never beat" : $1 " ok")
    out = out (out == "" ? "" : ", ") s }
    END { if (n) print "- Group watch: " out (n > 6 ? ", +" n - 6 " more" : "") }'
fi
# Manager follow-ups waiting for a deploy (#3945): count + first lines.
# Env (tests): AFTER_DEPLOY_CMD (empty = off).
AD=${AFTER_DEPLOY_CMD-$P/tools/after-deploy}
if [ -n "$AD" ] && af=$(STATE_DIR="$ST" timeout 5 "$AD" list 2>/dev/null) && [ -n "$af" ]; then
  echo "- Follow-ups waiting for a deploy: $(printf '%s\n' "$af" | wc -l)"
  printf '%s\n' "$af" | head -5 | cut -c1-200 | sed 's/^/  /'
fi
# Delegate ledger (#4834): dead count, oldest pending full-spec job,
# re-queue command. No delegate.jsonl: no line. Env (tests):
# DELEGATE_LEDGER_CMD (empty = off).
DLC=${DELEGATE_LEDGER_CMD-$P/tools/delegate-ledger}
if [ -n "$DLC" ] && [ -s "$ST/delegate.jsonl" ]; then
  # #4871: the board's saved copy (no gh) so a hand-made card is not pending.
  DLCC=${BOARD_CARDS_CACHE:-${GH_LIMIT_DIR:-$HOME/.local/state/claude-setup/gh-limit}/cards-v2.json}
  [ -f "$DLCC" ] || DLCC=/dev/null
  STATE_DIR="$ST" timeout 5 "$DLC" --summary --cards-cache "$DLCC" 2>/dev/null | head -n 1
fi
# Any ALERT-* file (watchdog, sudo-window audit, ...): fix the cause,
# then delete the file.
for f in "$ST"/ALERT-*; do
  [ -s "$f" ] || continue
  echo "- ALERT (${f##*/ALERT-}): $(head -c 300 "$f")"
  echo "  Find the cause, fix it, then delete $f"
done
# Stop judge reads one bundled rules file (it cannot list folders).
STATE_DIR="$ST" sh "$(dirname "$0")/write-stop-rules-bundle.sh" >/dev/null 2>&1 \
  || echo "- WARNING: could not bundle stop rules; the Stop judge sees none."
# Office watchdog age (#481, design 7): flagged only when its timer is
# enabled (same rule as wake-idle-claude.sh). Env (tests): SYSTEMCTL_CMD.
WJ=$ST/watchdog.json WM=${WATCHDOG_MAX_MIN:-15}
if timeout -k 5 5 "${SYSTEMCTL_CMD:-systemctl}" --user is-enabled -q office-watchdog.timer >/dev/null 2>&1; then wt=1; else wt=""; fi
if [ -f "$WJ" ]; then
  wa=$(( ($(date +%s) - $(date -r "$WJ" +%s)) / 60 ))
  if [ -z "$wt" ]; then echo "- Office watchdog: last run $wa min ago (timer not installed)"
  elif [ "$wa" -gt "$WM" ]; then
    echo "- Office watchdog: last run $wa min ago"
    echo "  WARNING: over $WM min; the watchdog stopped. Check office-watchdog.timer."
  else echo "- Office watchdog: last run $wa min ago"; fi
elif [ -n "$wt" ]; then
  echo "- Office watchdog: never ran (no watchdog.json)"
  echo "  WARNING: timer enabled but no run; check office-watchdog.timer."
else
  echo "- Office watchdog: not installed"
fi
# Major digest (#1153): last success older than DIGEST_MAX_H (13 h) is
# an alarm when it is scheduled: its job is on in weekly-report.timer
# (#1864), or the old major-digest.timer is still enabled (the time
# between deploy and switch-over).
# Env (tests): SYSTEMCTL_CMD, WEEKLY_REPORT_ENABLE_DIR.
sc_on() {
  timeout -k 5 5 "${SYSTEMCTL_CMD:-systemctl}" --user \
    is-enabled -q "$1" >/dev/null 2>&1
}
WD=${WEEKLY_REPORT_ENABLE_DIR:-$HOME/.config/claude-setup/weekly-report.d}
if sc_on major-digest.timer \
  || { [ -e "$WD/major-digest" ] && sc_on weekly-report.timer; }; then
  DK=$ST/major-digest-ok
  if [ -f "$DK" ]; then
    da=$(( ($(date +%s) - $(date -r "$DK" +%s)) / 3600 ))
    if [ "$da" -gt "${DIGEST_MAX_H:-13}" ]; then
      echo "- ALARM: major digest last ran $da h ago (limit ${DIGEST_MAX_H:-13} h). Check weekly-report.timer and the journal."
    fi
  else
    echo "- ALARM: major digest timer is on but never succeeded (no $DK)."
  fi
fi
[ -e "$ST/PAUSE" ] && echo "- Watchdog paused (file $ST/PAUSE; expires 60 min after it was made)."

# Result of root maintenance run while Claude was stopped
# (modules/system/maintenance). Shown once, then archived.
MR=$ST/maintenance-result.md
if [ -s "$MR" ]; then
  echo "- MAINTENANCE RESULT (ran while Claude was stopped; check it,"
  echo "  then update ~/claude-setup-private/wiki/server-changelog.md):"
  head -c 2000 "$MR" | sed 's/^/    /'
  mv -f "$MR" "$MR.shown"
fi

# Handoff: written by Claude before a planned restart or reboot. Shown
# once (first), then archived, so a later session does not redo it.
# Not on compaction (same session): a handoff written for the coming
# restart would be archived before the restart reads it (2026-12-11).
H=${HANDOFF_FILE:-$HOME/.local/state/claude-setup/handoff.md}
# #1991 (rca 0009): restart-claude-work.sh leaves $ST/HANDOFF-EXPECTED.
# A fresh start (not compaction) that finds the stamp but no handoff
# raises pain handoff_missing (key = stamp time: once per restart), then
# clears the stamp. Silent; a failing pain call changes nothing.
# Env (tests): PAIN_CMD (empty = off).
HE=$ST/HANDOFF-EXPECTED
if [ -e "$HE" ] && [ "$src" != compact ]; then
  if [ ! -s "$H" ]; then
    PAIN_CMD=${PAIN_CMD-$P/tools/pain-raise}
    if [ -n "$PAIN_CMD" ] && [ -x "$PAIN_CMD" ]; then
      timeout 10 "$PAIN_CMD" --kind handoff_missing --source rca.0009 --subject "restart handoff" --severity 2 --key "handoff-missing-$(stat -c %Y "$HE" 2>/dev/null)" --retry-s 0 --text "fresh session after a planned restart found no handoff.md" --evidence "stamp $HE present, $H missing or empty" >/dev/null 2>&1 || :
    fi
  fi
  rm -f "$HE"
fi
if [ -s "$H" ] && [ "$src" != compact ]; then
  echo "- HANDOFF from the previous session (read this first; written"
  echo "  $(date -r "$H" '+%Y-%m-%d %H:%M %Z')):"
  head -c 4000 "$H" | sed 's/^/    /'
  [ "$(wc -c < "$H")" -le 4000 ] || echo "    [cut at 4000 characters; full text: $H.done-*]"
  A="$H.done-$(date +%Y%m%d-%H%M%S)"
  mv "$H" "$A" 2>/dev/null && echo "  (archived to $A)"
fi

# Memory, swap and Claude count. Two Claudes on this small server froze
# it (2026-12-07). Env (tests): MEMINFO, MEM_WARN_MB, CLAUDE_COMM.
MI=${MEMINFO:-/proc/meminfo}
mem=$(awk '/^MemAvailable/ {print int($2/1024)}' "$MI" 2>/dev/null)
swp=$(awk '/^SwapTotal/ {t=$2} /^SwapFree/ {f=$2} END {if (t) print int((t-f)/1024) " of " int(t/1024)}' "$MI" 2>/dev/null)
[ -n "$mem" ] && echo "- Free memory: ${mem} MB${swp:+ (swap used: $swp MB)}"
if [ -n "$mem" ] && [ "$mem" -lt "${MEM_WARN_MB:-150}" ]; then
  echo "  WARNING: low memory. Avoid heavy work (dnf, wide greps); check: pgrep -a claude"
fi
cl=""; ot=""
for p in /proc/[0-9]*; do
  [ "$(cat "$p/comm" 2>/dev/null)" = "${CLAUDE_COMM:-claude}" ] || continue
  [ "$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 2p)" = daemon ] && continue
  # The claude binary also serves as ugrep (grep in the Bash tool):
  # same comm, other argv0. Only argv0 "claude" is a session.
  a0=$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 1p)
  [ "${a0##*/}" = "${CLAUDE_COMM:-claude}" ] || continue
  # A child of a Claude (helper it spawns) is not a second session.
  pp=$(awk '/^PPid:/ {print $2}' "$p/status" 2>/dev/null)
  [ "$(cat "/proc/$pp/comm" 2>/dev/null)" = "${CLAUDE_COMM:-claude}" ] && continue
  # Other users' Claudes (claude2 test runs, #107) use RAM but are
  # not mine to stop: list them, do not warn. Env (tests): OWN_UID.
  u=$(awk '/^Uid:/ {print $2}' "$p/status" 2>/dev/null)
  if [ "$u" != "${OWN_UID:-$(id -u)}" ]; then
    ot="$ot ${p#/proc/}($(id -nu "$u" 2>/dev/null || echo "$u"))"; continue
  fi
  # #2682: my own `claude -p ...` (shadow draft, L2 dispatch call) is a
  # one-shot helper, not a second session.
  case "$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 2p)" in -p|--print) continue ;; esac
  cl="$cl ${p#/proc/}"
done
[ -n "$ot" ] && echo "- Other users' Claude sessions (not mine, info only):$ot"
n=$(echo "$cl" | wc -w)
if [ "$n" -gt 1 ]; then
  echo "  WARNING: $n Claude sessions running (pids:$cl). RAM fits one: ask the user which to keep."
fi

if command -v rpm >/dev/null 2>&1 && rpm -q kernel-core >/dev/null 2>&1; then
  new=$(rpm -q --last kernel-core | head -n 1 | awk '{print $1}' | sed 's/^kernel-core-//')
  if [ "$new" = "$(uname -r)" ]; then echo "- Kernel: newest installed is running"
  else echo "- Kernel: reboot needed (running $(uname -r), installed $new)"; fi
fi

# Session state: written by write-session-state.py before a planned
# restart. Show the user's last messages and the newest activity, once.
SS=${SESSION_STATE_FILE:-$HOME/.local/state/claude-setup/session-state.md}
if [ -s "$SS" ]; then
  echo "- SESSION STATE of the previous session (what happened; full: $SS.done-*):"
  sed -n '/^## User/,/^## Recent activity/p' "$SS" | head -c 2500 | sed 's/^/    /'
  echo "    ...newest activity:"
  sed -n '/^## Recent activity/,$p' "$SS" | tail -c 1500 | sed 's/^/    /'
  A="$SS.done-$(date +%Y%m%d-%H%M%S)"
  mv "$SS" "$A" 2>/dev/null
fi

if [ -f "$SNAP" ]; then echo "- Last config snapshot: $(tail -n 1 "$SNAP" | cut -c1-70)"
else echo "- Config snapshot: no log yet"; fi

# gsu run in progress (#97, wiki/plans/gsu-watch-and-fix.md): run.log
# without audit.md, changed in the last 6 h (a crashed run never writes
# audit.md; the age limit stops it showing forever). Read-only (v6 logs
# are readable by Claude's group). Failed runs: watch-gsu-runs.py.
# A run.log whose last line is script(1)'s "Script done on ..." has
# ended (aborted before the audit), so it is not in progress.
GP=$(dirname "$0")/../gsu-run/gsu-path   # new log dir, else old (#1094)
GL=${GSU_LOGROOT:-$("$GP" log 2>/dev/null || echo /var/log/claude-sudo-window)}
for d in "$GL"/[0-9]*-[0-9]*; do
  [ -f "$d/audit.md" ] && continue
  [ -n "$(find "$d/run.log" -mmin -360 2>/dev/null)" ] || continue
  tail -n 1 "$d/run.log" | grep -q '^Script done on ' && continue
  echo "- gsu run IN PROGRESS: $d (follow it: tail -f $d/run.log;"
  echo "  last: $(tail -n 1 "$d/run.log" | cut -c1-80))"
done

# The user's board (tools/board, decisions 0017, 0041): Now, Waiting,
# Pending approval (#455: waits for a gsu run or deploy tap), then
# Queued (all waiting work, by priority). Max 10 s; never fails.
# #792: BOARD_STALE_OK=1: a slow refresh shows the last copy, "(copy N min old)".
if [ "${BOARD_CMD+set}" = set ]; then B=$BOARD_CMD
else B=$P/tools/board; [ -f "$HOME/.config/claude-setup/board.env" ] || B=""; fi
if [ -n "$B" ]; then
  if out=$(BOARD_STALE_OK=1 timeout 10 "$B" list Now "Waiting on user" "Pending approval" Queued 2>&1); then
    echo "- Board (Queued: take the top card by priority):"
    printf '%s\n' "$out" | head -n 25 | cut -c1-100 | sed 's/^/    /'
    # #495: the approval queue count (cards waiting on a gsu run / deploy tap)
    echo "- Approval queue: $(printf '%s\n' "$out" | grep -c '^#[0-9]* \[Pending approval\]') card(s) wait for gsu/deploy"
  else
    echo "- Board: could not read it ($(printf '%s' "$out" | head -n 1 | cut -c1-80 | grep . || echo 'no answer in 10 s, no saved copy'))"
  fi
  # QA watch (#83, wiki/plans/qa-watch.md): local file, no gh calls.
  qa=$(timeout 5 "$B" qa-due 2>/dev/null)
  if [ -n "$qa" ]; then
    echo "- QA watch (due: auto-closes via board qa-close; never close it yourself, #167;"
    echo "  note due: tools/write-qa-notes posts it by itself, #4777):"
    printf '%s\n' "$qa" | head -n 10 | cut -c1-100 | sed 's/^/    /'
    # #4777: no hand line for a clean card; name the next auto run, the
    # alerted cards (the only hand notes), or a stale write-qa-notes.
    printf '%s\n' "$qa" | QA_NOW=${QA_NOW:-$(date +%s)} timeout 5 python3 -I -c '
import json, os, re, sys, time
st, now = sys.argv[1], float(os.environ["QA_NOW"])
due = [m.group(1) for m in (re.match(r"#(\d+) QA note due", l) for l in sys.stdin) if m]
if not due:
    sys.exit(0)
try:
    last = float(open(st + "/write-qa-notes.last").read().strip())
except (OSError, ValueError):
    last = 0
try:
    al = json.load(open(st + "/write-qa-notes.alerted.json"))
except (OSError, ValueError):
    al = {}
hm = lambda t: time.strftime("%H:%M", time.localtime(t))
if now - last > 7200:
    print("    write-qa-notes stale since " + (hm(last) if last else "never")
          + ": file that fault, do not write the notes by hand")
else:
    clean = [n for n in due if n not in al]
    if clean:
        print("    posts by itself at about " + hm(max(now, last + 3300))
              + " (tools/write-qa-notes, next run): "
              + " ".join("#" + n for n in clean))
for n in due:
    if n in al:
        f = ", ".join(al[n]) if isinstance(al[n], list) else str(al[n])
        print(("    needs the manager: #%s: %s (alerted)" % (n, f))[:100])
' "$ST" 2>/dev/null
  fi
fi
# #2815: "Manager step from PR" cards in Queued untouched for 24 h+,
# from the board's saved copy (tools/board cards-v2.json; no gh calls).
CC=${BOARD_CARDS_CACHE:-${GH_LIMIT_DIR:-$HOME/.local/state/claude-setup/gh-limit}/cards-v2.json}
[ -f "$CC" ] && timeout 5 python3 -I -c '
import json, sys, time
from datetime import datetime
def ts(v):
    try: return datetime.fromisoformat(v.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError): return None
now, old = time.time(), []
for c in json.load(open(sys.argv[1])).get("items") or []:
    t = [x for x in (ts(c.get("updated")), ts(c.get("iu"))) if x]
    if (c.get("status") == "Queued" and c.get("state") == "OPEN" and c.get("number")
            and (c.get("title") or "").startswith("Manager step from PR")
            and t and now - max(t) > 86400):
        old.append((max(t), c["number"]))
if old:
    old.sort()
    print("- Manager steps waiting: %d (oldest %dd): %s" % (len(old),
          (now - old[0][0]) // 86400, " ".join("#%d" % n for _, n in old[:8])))
' "$CC" 2>/dev/null
# Oldest open manager wait (#4067, RCA 0037): phase5 events file,
# read only; no line when nothing waits.
mw=$(timeout 5 python3 -I "$(dirname "$0")/../../pain/detect-manager-wait" --oldest 2>/dev/null)
[ -n "$mw" ] && echo "- Oldest manager wait: ${mw##* } min (${mw% *})"
# Rule gate (#4321, decision 0296): manager rule breaks of the last 24 h.
rg=$(timeout 5 python3 -I "$(dirname "$0")/../office-watchdog/check-office.py" --facts 2>/dev/null)
[ -n "$rg" ] && echo "- $rg"
# Corrections without RCA (#4370, decision NNNN): one line, none when 0.
cg=$(timeout 8 python3 -I "$(dirname "$0")/user-corrections.py" --facts 2>/dev/null)
[ -n "$cg" ] && echo "- $cg"
# Planner line (card 3350, part of #1728): P0 cards, adopted, delegate
# open, last tick; local files only, "unknown" for a missing one, never
# fails. Env (tests): PLANNER_FACTS (empty = off).
PF=${PLANNER_FACTS-$(dirname "$0")/planner-facts.py}
[ -n "$PF" ] && timeout 5 python3 -I "$PF" "$ST" "$CC" 2>/dev/null
# User key with no card (#4797): an open user-priority delegate key with no
# card after 60 min. Local files. Env (tests): USER_KEY_FACTS (empty = off).
UK=${USER_KEY_FACTS-$(dirname "$0")/user-key-facts.py}
[ -n "$UK" ] && timeout 5 python3 -I "$UK" 2>/dev/null
# P0 support (#4497, decision 0318): a P0 signal over its threshold shows the
# open delegate key that covers it, or "none" + a rule break. Local files.
# Env (tests): P0_SUPPORT_CMD (empty = off).
PS=${P0_SUPPORT_CMD-$(dirname "$0")/p0-support.py}
[ -n "$PS" ] && STATE_DIR="$ST" timeout 5 python3 -I "$PS" --facts 2>/dev/null
# Decisions backlog (#3401, part of #1728): records in wiki/decisions
# whose Status line starts with "proposed" (also after a "Date: ..."
# part, or in bold): count and lowest number.
# Local files only; no line when the folder is missing.
if [ -d "$P/wiki/decisions" ]; then
  dp=$(grep -ilE '^(Date:.*[.;] +)?Status: *[*]*proposed' "$P"/wiki/decisions/[0-9]*.md 2>/dev/null | sed 's|.*/||; s|-.*||' | sort | head -n 20000)
  if [ -n "$dp" ]; then echo "- Decisions proposed: $(printf '%s\n' "$dp" | wc -l) (oldest $(printf '%s\n' "$dp" | head -n 1))"
  else echo "- Decisions proposed: 0"; fi
fi
# Secretary (wiki/plans/github-secretary.md): GitHub items reach Claude
# one at a time. No Monitor watch (#72: each 30-min expiry cost a full
# turn): claude-wake.timer (no AI) wakes an idle Claude, the Stop hook
# hands items over while Claude works.
SEC=${SECRETARY_CMD-$P/tools/secretary}
if [ -n "$SEC" ] && st=$(timeout 10 "$SEC" status 2>/dev/null); then
  echo "- Secretary queue: $st"
  echo "  Do NOT start a Monitor watch (usage, #72): claude-wake.timer wakes"
  echo "  you when idle; the Stop hook hands items over while you work."
  echo "  Handle items one at a time: tools/secretary next."
fi
exit 0
