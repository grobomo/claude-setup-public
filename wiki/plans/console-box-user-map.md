# Console box: which podman user option lets the box user write (#5387)
<!-- Index: Console box user map (#5387) || measured: keep-id:uid=1000,gid=1000 lets the box user write the session folder -->

Status: measured; `start-console-session.sh` is not changed by this page (a later card adds the option).

## Problem
`start-console-session.sh` makes the session folder `0700`, owned by the host user `console-runner`, and mounts it at `/out`. The box image runs as `USER runner` (uid 1000, [console-box-image.md](console-box-image.md)). Rootless podman maps container uid 1000 to a sub-uid, not to `console-runner`, so the box cannot write `/out` and the survey would fail at its first file.

## Measurement
Rootless podman, a folder `0700` owned by the calling user, debian:12 image, each try creates one file as uid 1000 in the folder. Repeat with `modules/console-runner/tests/test_box_user_map.sh` (skips without podman or a local image).

| Option | Uid in box | Write | Owner of the new file on the host |
|---|---|---|---|
| none (image has no USER) | 0 | yes | the calling user |
| `--user 1000` | 1000 | no (Permission denied) | none |
| `--userns=keep-id --user 1000` | 1000 | no | none |
| `--userns=host --user 1000` | 1000 | no | none |
| `--userns=keep-id` (no `--user`) | the host uid | yes | the calling user; but the box user is no longer `runner` |
| `--userns=keep-id:uid=1000,gid=1000 --user 1000:1000` | 1000 | yes | the calling user |
| `--user 1000 --volume ...:U` | 1000 | yes | a sub-uid: the host user then cannot read its own folder |

## Choice
Add `--userns=keep-id:uid=1000,gid=1000 --user 1000:1000` to the `podman run` in `run_box`. The box user stays `runner`, files land owned by `console-runner` so the export and retention steps can read them, and the folder stays `0700`. Not `:U` (it hands the folder to a sub-uid) and not root in the box.

## Next
A card to add the option to `run_box` with a test in `tests/test_console_session_start.sh` (PR 4350 edits that file, so it waits).
