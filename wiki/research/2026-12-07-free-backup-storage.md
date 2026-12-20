# Research: free off-site storage for restic (2026-12-07)
<!-- Index: Free off-site storage for restic -->

Asked on #11: VPS spending OK, GitHub Actions not; use free tiers if
possible. Data size today: about 100 MB (repo, Claude config and
transcripts, state).

## Community opinion (Reddit, not official)
- Backblaze B2 is the most named restic/rclone off-site target; one
  user says the free 10 GB is enough. BorgBase, Hetzner Storage Box,
  rsync.net and a machine at a relative's house also named.
  - https://reddit.com/r/selfhosted/comments/1y7drx6/experienced_homelab_owner_but_want_to_improve/
  - https://reddit.com/r/selfhosted/comments/1we6jj9/a_server_backup_solution_that_actually_works/
- r/restic search for free tiers: nothing on topic.

## Free tiers (search results; to verify at signup)
- BorgBase: 10 GB free; restic repositories over REST (founder's post:
  https://forum.restic.net/t/restic-repositories-on-borgbase-com-benchmark/5602).
- Backblaze B2: first 10 GB free; free downloads up to 3x average
  stored (https://www.backblaze.com/pricing.md). The pricing page
  disallows automated reading in robots.txt; not fetched.
- Cloudflare R2: 10 GB-month free, free egress; Object Lock needs the
  paid plan (tutorial: https://linuxjunkies.org/guides/offsite-backups-to-b2-r2-s3).

## Fit with decision 0006 (append-only)
restic on plain S3 needs delete rights (lock files), so a hacked server
could delete B2/R2 backups (forum:
https://forum.restic.net/t/restic-backblaze-best-practice/4551).
A restic-aware host with an append-only key avoids that.

## Recommendation (posted on #11)
BorgBase free 10 GB, append-only key on the server; B2 free as an
optional second copy. Waiting on the user (account needs their email).
