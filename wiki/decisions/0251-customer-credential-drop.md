# 0251: customer credential drop by encrypted file (#3616)
<!-- Index: 0251 Customer credential drop by encrypted file || proposed, pin of #1199 -->
Topics: security wiki-and-docs

Status: proposed 2026-12-27. Not accepted until the manager or the user says so. Designs the "one-time encrypted drop" that [wiki/decisions/0109-provider-console-access.md:19](0109-provider-console-access.md) left for a later card.

## Context
A real customer cannot run gsu, the root-terminal path used for the practice run. The login must still reach the runner without passing through chat, e-mail or GitHub in the clear, and must be deleted at the end of the time box. Full design: [customer-credential-drop](../plans/customer-credential-drop.md).

## Options
1. GnuPG: customer encrypts to our public key.
2. age: same idea with a smaller tool, not in the AlmaLinux base.
3. A zip or openssl file with a shared password.

## Choice
Option 1. A dedicated key pair per engagement, public key and fingerprint to the customer by two channels, the encrypted file in a drop folder only the runner user can read, and root deleting the file and the key pair at the end of the time box. Option 2 is the fallback after its own rule 6 review.

## Why
- Only the runner user can decrypt, so a leaked ciphertext is useless.
- GnuPG comes from the signed AlmaLinux repositories: no new third-party part to pin or review.
- Option 3 has no private key, so whoever learns the password reads the login.
- Open points (upload path, key passphrase, Windows steps) are listed in the plan, not decided here.
