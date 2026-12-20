# 0076 Shared browser image tar in /var/tmp (#693)
<!-- Index: 0076: shared browser image tar in /var/tmp (#693) -->

Status: accepted 2026-12-15 (manager, on merge of PR 483); was proposed 2026-12-15 (claude3, card #693; manager accepts on merge). Follows #670.

## Context
Workers load the browser image from a tar (`tools/check-comms-app-browser --setup`). The manager's home is mode 700, so a tar in `~/` is unreadable to worker accounts.

## Options
(a) Tar in the manager's home: workers cannot read it.
(b) A shared group directory: needs root (gsu) to create and chgrp.
(c) `/var/tmp/claude-browser-image/` (dir 755, tar 644): no sudo, readable by all.

## Choice
(c), with the hash pinned outside the tar's directory (see Why).

## Why
- The image holds only distro and EPEL packages (0043, 0044): nothing secret, so world-readable is fine.
- `/var/tmp` has the sticky bit: only the file's owner (the manager) can replace or delete it. Workers can read but not swap it.
- `--setup` runs `sha256sum -c` before `podman load` and exits 2 on mismatch, so a corrupt or partial tar is not loaded.
- Threat (manager review of #479): the sticky bit stops deleting another user's file, not creating the directory first. Any account could plant its own dir, tar and `.sha256`, and every worker would `podman load` it. A checksum stored next to the tar proves nothing: the same writer sets both.
- So loading needs: `BROWSER_TAR_OWNER` (user name or uid) must own the dir and the tar, and neither may be group- or world-writable; `BROWSER_TAR_SHA256` (the pinned hash, set in an env file workers cannot write) must match `sha256sum` of the tar. A missing owner or hash, a wrong owner, a writable path or a mismatch: exit 2 before `podman load`.
- Limit: /var/tmp is not cleaned at reboot, but may be by tmp cleanup policy after long disuse; re-save the image if it vanishes.
