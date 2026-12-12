#!/bin/sh
# shellcheck disable=SC2015,SC2012
# Tests for extract-video-frames.sh (#229). Needs podman and the
# image (build-video-frames-image.sh); skips (exit 0) without them.
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd); S=$HERE/extract-video-frames.sh
IMAGE=${IMAGE:-localhost/claude-video-frames:latest}
if ! podman image exists "$IMAGE" 2>/dev/null; then
  echo "skip: no image $IMAGE"; exit 0; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "  ok    $1"; }
no() { fail=$((fail+1)); echo "  FAIL  $1"; }
# sample: 15 s red then 15 s blue, HEVC (like an iPhone video)
podman run --rm --network=none --userns=keep-id:uid=1000,gid=1000 \
  -v "$T:/w:Z" "$IMAGE" -loglevel error \
  -f lavfi -i color=red:s=320x240:d=15:r=30 \
  -f lavfi -i color=blue:s=320x240:d=15:r=30 \
  -filter_complex '[0][1]concat=n=2' -c:v libx265 -x265-params log-level=none \
  -tag:v hvc1 /w/sample.mov || { echo "cannot make sample"; exit 1; }

sh "$S" "$T/sample.mov" "$T/o" >"$T/out" 2>&1; rc=$?
[ $rc -eq 0 ] && ok "V1 HEVC video: exit 0" || no "V1 rc=$rc $(cat "$T/out")"
got=$(cd "$T/o" 2>/dev/null && ls | tr '\n' ' ')
[ "$got" = "frame_0000.jpg frame_0010.jpg frame_0015.jpg frame_0020.jpg " ] \
  && ok "V2 kept: first, every 10 s, the change at 15 s" || no "V2 got: $got"
grep -q '^4 frames in' "$T/out" && ok "V3 says how many" || no "V3"

# not a video (a playlist named /in/video is not
# auto-detected by ffmpeg 7; the whitelist is extra)
printf '#EXTM3U\n#EXTINF:10,\nhttp://203.0.113.5/x.ts\n' > "$T/evil.m3u8"
sh "$S" "$T/evil.m3u8" "$T/e" >"$T/out" 2>&1; rc=$?
[ $rc -ne 0 ] && [ -z "$(ls "$T/e")" ] \
  && ok "V4 not a video: refused, no frames" || no "V4 rc=$rc"

sh "$S" "$T/none.mov" "$T/n" >/dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "V5 missing video: exit 2" || no "V5 rc=$rc"
SCENE='0.1;x' sh "$S" "$T/sample.mov" "$T/b" >/dev/null 2>&1; rc=$?
[ $rc -eq 2 ] && ok "V6 bad SCENE: exit 2" || no "V6 rc=$rc"
echo "passed: $pass failed: $fail"; [ $fail -eq 0 ]
