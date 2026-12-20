# 0006 Backup and disaster recovery (BDR)
<!-- Index: 0006 Backup and disaster recovery || (proposed) -->

Date: 2026-12-05. Status: proposed (waiting on user choices, see plan).
Details: [plans/backup-and-recovery.md](../plans/backup-and-recovery.md)

## Context

If this server dies, we must resume work on a new server without re-establishing context.
User's rules: **encrypt everything possible**; a second VPS is acceptable; the setup must
be publishable so others can restore their own Claude.

## Decision

- **Tool: restic.** Encrypts on the client before upload ("all files are encrypted with
  AES-256 in counter mode", authenticated with Poly1305-AES), keeps versioned snapshots,
  supports several keys per repository, and many storage backends.
  Sources: https://restic.readthedocs.io/en/stable/100_references.html,
  https://restic.readthedocs.io/en/stable/070_encryption.html. Packaged in EPEL 10.2
  (https://packages.fedoraproject.org/pkgs/restic/restic/).
- **3-2-1 rule:** 3 copies, on 2 kinds of storage, 1 off-site.
  1. Live server.
  2. Second VPS running restic's `rest-server --append-only`.
  3. Object storage at a different provider.
- **Append-only** so a hacked server cannot destroy its own backups: "allows creation of new
  backups but prevents deletion and modification of existing backups"
  (https://github.com/restic/rest-server). Old snapshots are pruned from the backup side,
  never from the live server.
- **Keys never live only on the server.** A recovery key is held only by the user.
- **Logins are not backed up.** Claude and gh logins are redone on the new server. A stolen
  backup then cannot be used to impersonate the user.

## Options rejected

| Option | Why not |
|---|---|
| Encrypted files (age/gpg) in a git repo | Git keeps every version forever; encrypted data cannot be deduplicated, so the repo grows without limit. No snapshot pruning. |
| borg | Similar to restic, but needs borg on the remote too; fewer storage backends. |
| Unencrypted private GitHub repo | Readable by anyone who gets the bot's token or GitHub access. |
| Full-disk encryption on the VPS | The hosting provider controls the hypervisor and sees the key at boot; little protection for the effort. |

## Limits of "encrypt everything"

GitHub must read issues, PRs, and code to run them, so **live project repos cannot be
end-to-end encrypted**. They are protected by being private and by the bot's limited access.
Their backups are encrypted.
