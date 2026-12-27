# Terms and risks
<!-- Index: Terms and risks (#1203) || DRAFT, not legal advice; data flows, no warranty -->

Draft. Not legal advice. Needs review by a lawyer before use with real customers.

Version: v1 (draft)

## What the software does
Claude runs commands on your server as the user you give it, and as root only where a step says so and you approved it. You own the server and every account.

## Data flows
- GitHub (your repos, your account): code and issues you choose to store there.
- Anthropic API (your prompts and files Claude reads): leaves your server when Claude works. Anthropic's own terms apply.
- log forwarding (off by default, only if you ask): never on unless you ask in writing.

Who can see it: you, the service named above, and us only if you ask for help and share it.

## What we keep
Each line names the data, where it is kept and for how long. All of it is kept in a private place for you, never in the public repo.
- **Setup issue**: your private setup issue on our private board, kept until you ask us to delete it.
- **Acceptance record**: the terms version and file hash, kept in a private place until you ask us to delete it.
- **Action log**: time, page URL, action and your approving tap, kept in the private log place for the consent profile's retention_days (30 days in the current profiles), then deleted.
- **Masked screenshots**: one per assisted-setup action, kept in the private place for the consent profile's retention_days (30 days in the current profiles), then deleted.
- **Server IPs**: the addresses of your servers, kept in the private place until you ask us to delete them.

## No warranty
The software is provided as is, with no warranty. You use it at your own risk. We are not liable for lost data, downtime or cost.

## Backups
Keep your own backups. Take one before the hardening step.

## Acceptance record
Comment "I accept terms vN" on your setup issue. The version and the file hash are recorded in a private place, never in the public repo.
