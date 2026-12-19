# Terms and risks
<!-- Index: Terms and risks (#1203) || DRAFT, not legal advice; data flows, no warranty -->

Draft. Not legal advice. Needs review by a lawyer before use with real customers.

Version: v0 (draft)

## What the software does
Claude runs commands on your server as the user you give it, and as root only where a step says so and you approved it. You own the server and every account.

## Data flows
- GitHub (your repos, your account): code and issues you choose to store there.
- Anthropic API (your prompts and files Claude reads): leaves your server when Claude works. Anthropic's own terms apply.
- log forwarding (off by default, only if you ask): never on unless you ask in writing.

Who can see it: you, the service named above, and us only if you ask for help and share it.

## No warranty
The software is provided as is, with no warranty. You use it at your own risk. We are not liable for lost data, downtime or cost.

## Backups
Keep your own backups. Take one before the hardening step.

## Acceptance record
Comment "I accept terms vN" on your setup issue. The version and the file hash are recorded in a private place, never in the public repo.
