#!/bin/sh
# Turn an untrusted video into frames to look at (#229, decision 0047).
# 1 frame/s is decoded; kept: the first, every one where the picture
# changed (scene score > SCENE), and 1 every 10 s. Files are named by
# second: frame_0042.jpg = 0:42.
# ffmpeg runs in a throwaway container: no network, no capabilities,
# read-only root, only the video (read-only) and OUTDIR mounted.
# Usage: extract-video-frames.sh VIDEO OUTDIR
# Env: SCENE (default 0.08), MAX_SECS (default 600: longer is cut),
#      IMAGE (default localhost/claude-video-frames:latest)
set -eu
[ $# -eq 2 ] || { sed -n '8,10p' "$0" >&2; exit 2; }
V=$1; O=$2
[ -f "$V" ] || { echo "no such video: $V" >&2; exit 2; }
SCENE=${SCENE:-0.08}; MAX_SECS=${MAX_SECS:-600}
IMAGE=${IMAGE:-localhost/claude-video-frames:latest}
case $SCENE in *[!0-9.]*|'') echo "bad SCENE" >&2; exit 2;; esac
case $MAX_SECS in *[!0-9]*|'') echo "bad MAX_SECS" >&2; exit 2;; esac
mkdir -p "$O"
V=$(realpath "$V"); O=$(realpath "$O")
F="fps=1,select='eq(n\\,0)+gt(scene\\,$SCENE)+not(mod(n\\,10))'"
# keep-id: container user 1000 writes OUTDIR as you
timeout $((MAX_SECS + 120)) podman run --rm --network=none \
  --cap-drop=all --security-opt=no-new-privileges --read-only \
  --pids-limit=256 --memory=1g \
  --userns=keep-id:uid=1000,gid=1000 \
  -v "$V:/in/video:ro,Z" -v "$O:/out:Z" "$IMAGE" \
  -nostdin -hide_banner -loglevel error \
  -protocol_whitelist file -t "$MAX_SECS" -i /in/video \
  -vf "$F" -fps_mode vfr -frame_pts 1 -q:v 3 /out/frame_%04d.jpg
n=$(find "$O" -name 'frame_*.jpg' | wc -l)
echo "$n frames in $O"
[ "$n" -gt 0 ]
