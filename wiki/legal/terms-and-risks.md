# Terms and risks
<!-- Index: Terms and risks (#1203) || DRAFT, not legal advice; data flows, no warranty -->

Draft. Not legal advice. Needs review by a lawyer before use with real customers.

Version: v2 (draft)

## What the software does
Claude runs commands on your server as your own login, never as root. Every change that needs root is a box marked [customer box]: Claude shows it and stops, and you paste it yourself at the server's prompt and type your own password there. Your password never goes into Claude. You own the server and every account. The assisted console path has its own consent page.

## What step 10 changes as root
Step 10 of the quickstart (part 5 of the set-up guide) runs the vps-builder playbook as root through your [customer box] pastes. Each line below is one role of its first play, in the order it runs. On the VPS itself the run skips the deploy account (a remote builder's login), and the example inventory leaves the time zone and the extra roles unset.
- Installs all package updates; a reboot is left to you, by hand [vps_updates]
- Not run here: the deploy account is for a remote builder, and the run skips it [vps_deploy_user]
- Keeps your own login in the wheel group and rewrites its authorized_keys with the same keys; nothing new is made [vps_admin_user]
- Does nothing here: the read-only claude-ro login needs a key file the example inventory leaves empty [vps_claude_ro_user]
- Does nothing here: remote worker accounts need a worker list and a key file, both empty [vps_remote_workers]
- Does nothing here: the heartbeat timer needs a repo, an issue and a user, all empty [vps_monitoring]
- Turns off root ssh login, with a rollback timer; root can no longer log in over ssh [vps_ssh_root_off]
- Does nothing here: the example inventory sets an empty time zone, so the clock setting stays as it is [vps_timezone]
- Makes the system journal persistent, with a disk size limit [vps_journald]
- Adds audit watch rules and a log folder with no access for others [vps_auditd]
- Turns the firewall on, keeps ssh open and closes cockpit and dhcpv6-client [vps_firewall]
- Changes SELinux only when it is Disabled: sets it to permissive and relabels all files on a reboot; otherwise nothing [vps_selinux]
- Installs the OpenSCAP scan tools and applies the CIS fixes it can [vps_cis_baseline]
- Installs Claude Code from the signed package repo and makes the claude account, and turns on linger so its services keep running without a login [vps_claude_code]
- Turns off ssh password login, as a trial that undoes itself unless you log in again with your key [vps_ssh_key_only]

The data it reads and sends is under Data flows. To undo a role, see the Undo list in modules/vps-builder/README.md: one line per role.

## Risks
- A lost login: the key-only change is a 10-minute trial. If you close the window and cannot log in again with your key, wait for the trial to end (it undoes itself), or ask for help. Avoid it: keep the window open and log in again from a second window before the trial ends.
- No root ssh login after the run: log in as your own login. Recover: paste the root-login undo from the README Undo list at the server's prompt, or ask for help.
- A reboot after updates or an SELinux relabel: the run asks for it by hand. Avoid it: reboot only when the status says `trial: done, change kept`. If the login fails afterwards, wait a few minutes (the box relabels its files) and try again.
- No safe undo for package updates [vps_updates]: they are not rolled back. Avoid it: take a backup first. Recover: restore the backup or rebuild from the provider's image.
- No safe undo for the SELinux relabel [vps_selinux]: keep permissive. Recover: restore the backup.
- No safe undo for the CIS fixes [vps_cis_baseline]: only the scan tools can be removed. Recover: restore the backup.

## Data flows
- GitHub (your repos, your account): code and issues you choose to store there. During setup your server also downloads the pinned guide files and the builder from our public repo on GitHub (raw.githubusercontent.com, codeload.github.com); GitHub sees your server's IP address and what it asked for.
- Anthropic API (your prompts and files Claude reads): leaves your server when Claude works. Anthropic's own terms apply. During setup your server also downloads the Claude Code installer, its signing key and its package repo from Anthropic (claude.ai, downloads.claude.ai). Claude Code also sends Anthropic usage metrics (never your code, prompts or file paths) and, for some sign-ins, error reports; the Claude Code data usage page names them and how to turn them off (https://code.claude.com/docs/en/data-usage).
- Distro package mirrors (your server's IP address and the package names): every `dnf` install and update, in the guides and in the builder's updates, CIS and Claude Code steps, downloads packages from the mirrors your distro picks (AlmaLinux or another RHEL-family vendor and their mirror hosts). Their own terms apply.
- log forwarding (off by default, only if you ask): never on unless you ask in writing.

Who can see it: you, the services named above (including the distro package mirrors), and us only if you ask for help and share it.

## What we keep
Each line names the data, where it is kept and for how long. All of it is kept in a private place for you, never in the public repo.
- **Setup issue**: a private place kept for you alone, never the public repo, kept until you ask us to delete it.
- **Acceptance record**: the terms version and file hash, kept in a private place until you ask us to delete it.
- **Action log**: time, page URL, action and your approving tap, kept in the private log place for the consent profile's retention_days (30 days in the current profiles), then deleted.
- **Page-text files**: the masked page text of each assisted-setup action, one file per action, no image; kept in the private place for the consent profile's retention_days (30 days in the current profiles), then deleted.
- **Server IPs**: the addresses of your servers, kept in the private place until you ask us to delete them.

## No warranty
The software is provided as is, with no warranty. You use it at your own risk. We are not liable for lost data, downtime or cost.

## Backups
Keep your own backups. Take one before the hardening step.

## Acceptance record
Comment "I accept terms vN" on your setup issue. The version and the file hash are recorded in a private place, never in the public repo.
