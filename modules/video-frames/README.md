# video-frames

Turn a phone video (iPhone HEVC or H.264) into still frames Claude can look at (#229). ffmpeg comes from RPM Fusion and runs only inside a throwaway rootless podman container: no network, no capabilities, read-only, and only the one video plus an output folder mounted. Why: [decision 0047](../../wiki/decisions/0047-video-frames-container.md).

## Parts

- `Containerfile`: the image recipe (ffmpeg from RPM Fusion).
- `build-video-frames-image.sh`: builds the image. Run: `sh build-video-frames-image.sh`.
- `extract-video-frames.sh`: turns a video into frames. Run: `sh extract-video-frames.sh VIDEO OUTDIR`.
- `tests/`: `test_extract_video_frames.sh`.

## First steps
Needs rootless podman (`podman info` works as your user). About 0.85 GB of disk. From `modules/video-frames`:

```
sh build-video-frames-image.sh
S=extract-video-frames.sh
sh $S VIDEO OUTDIR
ls OUTDIR
```

The build checks the RPM Fusion signing key's fingerprint before importing it, and stops if it does not match. Expected: `OUTDIR` holds `frame_0000.jpg` and more.

## Use

```
S=extract-video-frames.sh
sh $S VIDEO OUTDIR
```

It decodes 1 frame per second and keeps the first frame, every frame where the picture changed, and 1 every 10 s. Files are named by second: `frame_0042.jpg` is 0:42.

Settings (environment):
- Variable `SCENE` (default 0.08): lower keeps more frames.
- Variable `MAX_SECS` (default 600): longer videos are cut.
- Variable `IMAGE`: the image name.

## Test

```
T=test_extract_video_frames.sh
sh tests/$T
```

It makes an HEVC sample (15 s red, then 15 s blue) and expects exactly frames 0, 10, 15 and 20. It also checks that bad input is refused. It skips if the image is not built (CI does not build it).

## Updating
Rebuild weekly and on any ffmpeg advisory: `sh build-video-frames-image.sh` (dnf in the build gets the current packages).
