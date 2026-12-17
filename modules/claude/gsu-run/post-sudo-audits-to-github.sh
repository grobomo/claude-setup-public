#!/bin/sh
# post-sudo-audits-to-github.sh v2
# Keeps a permanent record of every gsu run: one closed GitHub
# issue per window (label sudo-window). Body = the plan as granted;
# closing comment = the audit (commands run, unplanned ones, files
# changed). Runs as your normal user; no root.
#
# Reads audits from ~/.local/state/claude-setup/sudo-audits/<TS>.md
# (written by claude-sudo-window at the end of each window). Posts each
# one once: a <TS>.md.posted marker keeps the issue URL. If gh fails,
# no marker is written and the next run tries again.
#
# Config (untracked): ~/.config/claude-setup/sudo-window.env with
#   REPO=OWNER/REPO      (a PRIVATE repo: audits name paths and users)
# Run by the systemd user path unit claude-sudo-audit-post.path when a
# new audit appears; safe to run by hand any time.
# v2 (#106 F4): posts root's copy, ROOT_LOG/<TS>/audit.md (root-owned,
# Claude cannot edit it), and notes on the issue if the user copy
# differs. Falls back to the user copy, with a note, if root's copy
# is not readable (windows before gsu v6).
# Env (tests): STATE_DIR, CONFIG, ROOT_LOG.
set -u
# Placeholders for this server's username and hostname (env for tests).
MASK_USER=${MASK_USER:-$(id -un)}; MASK_HOST=${MASK_HOST:-$(hostname 2>/dev/null)}
mask() {
  sed -e "s/\b$MASK_USER\b/USER/g" ${MASK_HOST:+-e "s/$MASK_HOST/SERVER/g"}
}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
CONFIG=${CONFIG:-$HOME/.config/claude-setup/sudo-window.env}
AD=$ST/sudo-audits
GP=$(dirname "$0")/gsu-path   # new log dir, else old (#1094)
ROOT_LOG=${ROOT_LOG:-$("$GP" log 2>/dev/null || echo /var/log/claude-sudo-window)}
log() { echo "post-sudo-audits: $*"; logger -t post-sudo-audits "$*" 2>/dev/null || true; }

REPO=""
# shellcheck disable=SC1090
[ -f "$CONFIG" ] && . "$CONFIG"
[ -n "$REPO" ] || { log "ERROR: set REPO=OWNER/REPO in $CONFIG"; exit 1; }
command -v gh >/dev/null 2>&1 || { log "ERROR: gh (GitHub CLI) not found"; exit 1; }
[ -d "$AD" ] || exit 0

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
rc=0
for f in "$AD"/*.md; do
  [ -f "$f" ] || continue
  ts=$(basename "$f" .md)
  case "$ts" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]) ;; *) continue ;; esac
  [ -e "$f.posted" ] && continue
  # source: root's copy when readable (tamper-proof), else the user copy
  rf=$ROOT_LOG/$ts/audit.md
  if [ -r "$rf" ]; then
    src=$rf; note="Source: root's copy (audit.md in the gsu log)."
    cmp -s "$rf" "$f" || note="WARNING: the user copy DIFFERS from root's copy; posted root's copy."
  else
    src=$f; note="Source: the user copy (root's copy not readable)."
  fi

  when=$(echo "$ts" | sed 's/^\(....\)\(..\)\(..\)-\(..\)\(..\).*/\1-\2-\3 \4:\5/')
  n=$(sed -n 's/^## Commands run with sudo (\([0-9]*\)).*/\1/p' "$src" | head -1)
  # unplanned = indented lines between "## NOT IN THE PLAN" and the next blank line
  u=$(awk '/^## NOT IN THE PLAN/{p=1; next} p && /^$/{p=0} p && /^    /{c++} END{print c+0}' "$src")
  if [ "$u" -gt 0 ]; then res="$u unplanned"; else res=OK; fi
  title="gsu run $when: ${n:-?} cmds, $res"

  # body: header + plan; comment: the audit without the plan. Both pass
  # mask: no server username or hostname on GitHub (rule 8; issues and
  # their edit history become public if the repo does).
  {
    echo "Window \`$ts\` ($(date +%Z)). Result: **$res**."
    echo
    echo "## Plan as granted"
    echo
    if grep -q '^## Plan as granted' "$src"; then
      echo '```'; sed -n '/^## Plan as granted/,$p' "$src" | sed '1d'; echo '```'
    else
      echo "(plan not included in this audit: written before audits carried it)"
    fi
  } | mask | head -c 60000 > "$TMP/body.md"
  {
    echo "[claude] gsu run audit"; echo
    echo "$note"; echo
    echo "## Audit"; echo; echo '```'
    sed '/^## Plan as granted/,$d' "$src"
    echo '```'
  } | mask | head -c 60000 > "$TMP/comment.md"

  # issue made on an earlier run but its comment failed: reuse it (no
  # second issue for the same window)
  url=$(cat "$f.issue" 2>/dev/null || true)
  if [ -z "$url" ]; then
    tag=$("$(dirname "$0")/../../../tools/board" tag 2>/dev/null) || tag="[L4]"  # #414
    { printf "%s " "$tag"; cat "$TMP/body.md"; } > "$TMP/body.tagged"
    url=$(gh issue create -R "$REPO" --title "$title" --label sudo-window --body-file "$TMP/body.tagged") \
      || { log "ERROR: could not create the issue for $ts (will retry)"; rc=1; continue; }
    echo "$url" > "$f.issue"
  fi
  gh issue comment -R "$REPO" "$url" --body-file "$TMP/comment.md" >/dev/null \
    || { log "ERROR: issue $url made, audit comment failed (will retry)"; rc=1; continue; }
  gh issue close -R "$REPO" "$url" >/dev/null \
    || log "WARNING: $url not closed (the record is complete)"
  echo "$url" > "$f.posted"; rm -f "$f.issue"
  log "posted $ts: $url ($title)"
done
exit $rc
