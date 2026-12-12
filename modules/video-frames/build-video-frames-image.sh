#!/bin/sh
# Build (or rebuild, to pick up fixes) the
# ffmpeg image used by extract-video-frames.sh.
# Rootless podman; nothing is installed on the
# host. --no-cache: dnf always runs, so
# a rebuild gets current fixes. 0047.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
IMAGE=${IMAGE:-localhost/claude-video-frames:latest}
podman build --no-cache --pull=missing -t "$IMAGE" "$HERE"
podman run --rm --network=none "$IMAGE" \
  -hide_banner -decoders | grep -qw hevc \
  || { echo "image has no HEVC decoder" >&2; exit 1; }
echo "built $IMAGE (HEVC decoder present)"
