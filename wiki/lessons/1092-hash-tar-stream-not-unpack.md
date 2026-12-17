# Lesson: to checksum a restore, hash the tar stream with GNU tar `--to-command` instead of unpacking it; then the restore needs no free disk (#1092)

The first restore test unpacked the whole snapshot inside a container. A container's writable layer lives under `~/.local/share/containers`, on the same disk as everything else, and that disk had just filled up (#749): a large monthly restore could fill it again. GNU tar can run a command per regular file instead of writing it: `tar -x -f - --to-command='bash -c "$HASH1"'` gives the file on stdin and sets `TAR_FILENAME` and `TAR_MTIME` (may carry a fraction like `1767344645.123456789`: strip it with `${TAR_MTIME%%.*}`). Nothing is written, so the container can run with `--read-only --read-only-tmpfs=false`, which proves it.

Check: run the restore with `podman run --read-only --read-only-tmpfs=false`; if anything tries to write, it fails with "Read-only file system".
