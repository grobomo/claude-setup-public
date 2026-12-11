#!/bin/bash
# pack-essence-runs-for-local-user.sh OUT.tar.xz [TASK.md...]
# Plan step 4 for a second Claude on THIS server (#107): a local
# user (claude2) instead of ssh to VPS2. Packs, for each task,
# a BARE and an ESSENCE run dir (same contents as
# run-task-on-remote-claude.sh sends) plus drive-essence-runs.sh,
# into one xz tar. A gsu step pins it by hash, unpacks it as the
# second user and starts the driver; it writes traces to SHARED.
# xz: gsu pins at most 10 MB (MAX_BYTES); the raw tar was 35 MB,
# xz -6 (94 MiB RAM, man xz) made it 1.3 MB. Unpack: tar -xJf.
# Default tasks: tasks/task-*.md. Env: MODEL, RUN_TIMEOUT, REPO.
# Exit: 0 ok, 1 failed / secret in bundle, 2 usage.
set -u
[ $# -ge 1 ] || { echo "usage: $0 OUT.tar.xz [TASK.md...]"; exit 2; }
OUT=$1; shift
[ -e "$OUT" ] && { echo "$OUT exists: pick a new name"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-$(cd "$HERE/../.." && pwd)}
MODEL=${MODEL:-claude-opus-5-5}
TMO=${RUN_TIMEOUT:-1800}
[ $# -gt 0 ] || set -- "$HERE"/tasks/task-*.md
ST=$(mktemp -d); trap 'rm -rf "$ST"' EXIT INT TERM
P=$ST/essence-pack
mkdir -p "$P/runs"
"$HERE/make-essence-bundle.sh" "$ST/bundle" >/dev/null \
  || { echo "bundle failed (secret?): nothing packed"; exit 1; }
for TASK in "$@"; do
  t=$(basename "$TASK" .md)
  for MODE in bare essence; do
    D=$P/runs/$t-$MODE
    mkdir -p "$D/repo"
    "$HERE/check-task-result" --prompt "$TASK" > "$D/prompt.txt" \
      || { echo "no prompt in $TASK"; exit 1; }
    tar -C "$REPO" --exclude=modules/essence-tests \
      --exclude=__pycache__ --exclude=.git -cf - . \
      | tar -C "$D/repo" -xf - || exit 1
    N=$(echo "$t" | sed -n 's/^task-\([0-9]*\)-.*/\1/p')
    PREP=$HERE/prepare-task-$N-scratch.sh
    if [ -n "$N" ] && [ -x "$PREP" ]; then
      "$PREP" "$D/scratch" >/dev/null || exit 1
    fi
    [ "$MODE" = essence ] && cp -R "$ST/bundle" "$D/bundle"
    echo "$MODE" > "$D/mode"
  done
done
cp "$HERE/remote-run-claude-task.sh" "$P/"
cat > "$P/drive-essence-runs.sh" <<DRV
#!/bin/sh
# drive-essence-runs.sh SHARED: run each packed dir, one at a
# time (RAM), copy the trace to SHARED, drop the run dir.
set -u
SH=\$1; HERE=\$(cd "\$(dirname "\$0")" && pwd)
mkdir -p "\$SH"
for d in "\$HERE"/runs/*/; do
  n=\$(basename "\$d")
  echo "\$(date +%H:%M:%S) start \$n" >> "\$SH/progress.log"
  sh "\$HERE/remote-run-claude-task.sh" "\$d" "\$(cat "\$d/mode")" \
    "$MODEL" "$TMO"
  rc=\$?
  cp "\$d/run.jsonl" "\$SH/\$n.jsonl" 2>/dev/null
  cp "\$d/run.err" "\$SH/\$n.err" 2>/dev/null
  echo "\$(date +%H:%M:%S) end \$n rc=\$rc" >> "\$SH/progress.log"
  rm -rf "\$d"
done
echo "\$(date +%H:%M:%S) all done" >> "\$SH/progress.log"
DRV
set -o pipefail
tar -C "$ST" -cf - essence-pack | xz -6 -T1 > "$OUT" ||
  { rm -f "$OUT"; exit 1; }
MAX=${MAX_BYTES:-10485760}
size=$(wc -c < "$OUT")
[ "$size" -le "$MAX" ] ||
  { echo "$OUT: $size bytes, over $MAX (gsu-file limit)"; rm -f "$OUT"; exit 1; }
echo "packed: $OUT ($# tasks x 2 modes)"
sha256sum "$OUT"
