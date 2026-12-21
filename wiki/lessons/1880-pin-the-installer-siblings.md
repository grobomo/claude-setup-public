# Lesson: pin every file an installer reads from its own folder, and every folder (#1880)
Topics: security deploy-and-services

An installer run from /usr/local/lib/claude-maint/ reads its siblings from its own folder (`$HERE`), so pinning only the script leaves it nothing to install. The gsu-file step also never creates folders deeper than an allowlisted file-prefix, so each subfolder needs its own `file-prefix` line. A read-only check that needs `systemctl` is a small pinned script, not an allowlisted `systemctl` (that would let any steps file run any systemctl as root).

Check: `APPROVAL_QUEUE_TEST=1 REF=HEAD REPO_DIR=$PWD tools/approval-queue plan N` builds; change one pinned hash and it refuses.
