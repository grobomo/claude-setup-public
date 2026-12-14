# Lesson: a container test exposes what a real server hides (#319)

The remote-workers role copied a slice drop-in to `/etc/systemd/system/user-UID.slice.d/`. On a real server that directory often exists already, so the copy would have worked there by luck. In the almalinux:10 container it did not, and the copy failed. Fix: an explicit `file: state=directory` task before the copy. The role is now correct on any host, not only lived-in ones.

Second gotcha: `cmp` is not in the almalinux:10 image (diffutils is missing). Compare files with `sha256sum` instead, which is in coreutils everywhere.

Check: run role tests in a bare container, never only against the real target.
