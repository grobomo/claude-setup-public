# Job: prune-unpinned-images
<!-- Index: Job prune-unpinned-images || weekly removal of podman images no repo file names (#4151) -->

- Does: lists rootless podman images and removes each one whose name no file under modules/ or tools/ mentions. Pinned and dangling images are kept.
- When: weekly from the cleanups runner (timeout 5 min).
- Reads/writes: reads repo files; runs `podman rmi` on unpinned images.
- Log: its output line in the cleanups log (the dry run prints "would remove").
- Turn off: delete its line from the job list in modules/monitoring/cleanups/run-cleanups.sh; run `tools/prune-unpinned-images` by hand for a dry run.
