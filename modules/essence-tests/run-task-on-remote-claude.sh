#!/bin/bash
# run-task-on-remote-claude.sh HOST TASK.md bare|essence OUT.jsonl
# Run one essence task with a second Claude on HOST (plan step 4):
# a copy of this repo (minus this module: the hidden checks) goes to a
# throwaway HOME on HOST, plus the essence bundle in "essence" mode;
# `claude -p` runs there; its stream-json trace comes back to OUT.
# Plan: wiki/plans/essence-transfer-tests.md
# Env: SSH (default "ssh -o BatchMode=yes"), MODEL (claude-opus-5-5),
#   RUN_TIMEOUT seconds (1800), REPO, PRIVATE_WIKI (as the bundle).
# HOST needs: python3, timeout, cksum, claude logged in. No tar, git.
# Exit: 0 ok, 1 run failed / secret in bundle, 2 usage.
set -u
usage() { echo "usage: $0 HOST TASK.md bare|essence OUT.jsonl"; exit 2; }
[ $# = 4 ] || usage
HOST=$1 TASK=$2 MODE=$3 OUT=$4
case $MODE in bare|essence) ;; *) usage ;; esac
[ -f "$TASK" ] || { echo "no task file: $TASK"; exit 2; }
[ -e "$OUT" ] && { echo "$OUT exists: pick a new name"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-$(cd "$HERE/../.." && pwd)}
SSH=${SSH:-ssh -o BatchMode=yes}
MODEL=${MODEL:-claude-opus-5-5}
TMO=${RUN_TIMEOUT:-1800}

ST=$(mktemp -d); trap 'rm -rf "$ST"' EXIT INT TERM
"$HERE/check-task-result" --prompt "$TASK" > "$ST/prompt.txt" \
  || { echo "no prompt in $TASK"; exit 2; }
mkdir "$ST/repo"
tar -C "$REPO" --exclude=modules/essence-tests --exclude=__pycache__ \
  --exclude=.git -cf - . | tar -C "$ST/repo" -xf - || exit 1
# Task N may need a scratch folder: prepare-task-N-scratch.sh DIR.
N=$(basename "$TASK" | sed -n 's/^task-\([0-9]*\)-.*/\1/p')
PREP=$HERE/prepare-task-$N-scratch.sh
if [ -n "$N" ] && [ -x "$PREP" ]; then
  "$PREP" "$ST/scratch" >/dev/null || exit 1
fi
if [ "$MODE" = essence ]; then
  "$HERE/make-essence-bundle.sh" "$ST/bundle" >/dev/null \
    || { echo "bundle failed (secret?): nothing sent"; exit 1; }
fi
cp "$HERE/remote-run-claude-task.sh" "$ST/"

ID=run-$(date +%Y%m%d-%H%M%S)-$$
RD=essence-runs/$ID
X='import sys,tarfile; tarfile.open(fileobj=sys.stdin.buffer,'
X="$X"'mode="r|").extractall(filter="data")'
tar -C "$ST" -cf - . | $SSH "$HOST" \
  "mkdir -p $RD && chmod 700 essence-runs $RD && cd $RD && python3 -I -c '$X'" \
  || { echo "upload failed"; exit 1; }
echo "running $MODE on $HOST ($ID, model $MODEL)..."
$SSH "$HOST" "sh $RD/remote-run-claude-task.sh $RD $MODE $MODEL $TMO"
rc=$?
$SSH "$HOST" "cat $RD/run.jsonl" > "$OUT"
$SSH "$HOST" "cat $RD/run.err" > "$OUT.err" 2>/dev/null
[ -s "$OUT.err" ] || rm -f "$OUT.err"
$SSH "$HOST" "rm -rf $RD"
echo "trace: $OUT ($(wc -l < "$OUT") lines), claude exit $rc"
[ $rc = 0 ] || exit 1
