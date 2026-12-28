# Plan: customer credential intake by encrypted file (#3616, pin of #1199)
<!-- Index: Customer credential drop (#3616) || proposed; customer encrypts a login file to our key, only the runner user decrypts -->

Status: proposed. Decision record: [0251](../decisions/0251-customer-credential-drop.md). Nothing here is built; the practice run on #1199 keeps using gsu.

Why this page: a real customer cannot run gsu (a root terminal on our server). [0109](../decisions/0109-provider-console-access.md) says real customers use "a one-time encrypted drop ... designed and reviewed on a later card". This is that design. It is part of Track 2 of [new-customer-deploy](new-customer-deploy.md).

## Threat model
What we protect: the customer's provider login (and any API token), for the time box only.

Who could read it, and the answer:
- Chat, e-mail or GitHub carrying the file: they see only ciphertext. A copy of the file is useless without the private key.
- A worker or Claude session on our server: the private key and the decrypted text are readable by the runner user only (mode 0700 / 0600); workers and Claude run as other users.
- A later leak of the file: the file is deleted by root at the end of the time box, and the customer is told to change the password after the session anyway.
- A wrong key (an attacker swaps our public key): the customer checks the key fingerprint through a second channel (phone call or a message on a different service) before encrypting.
- The customer's own machine: out of scope; the customer deletes the plain file after encrypting.

Not covered: MFA stays with the customer, who approves the sign-in (0109); Claude never holds a TOTP seed or recovery code. Page text on the provider console is untrusted input (see the console phases of the parent plan).

## Options
Compared on who can decrypt, where the key lives, and supply-chain review (global rule 6).

| | A. GnuPG (`gpg`) | B. age (`age` / `rage`) | C. Password-protected zip or openssl |
|---|---|---|---|
| Who can decrypt | only the holder of our private key | only the holder of our private key | anyone who learns the shared password |
| Key storage | keyring dir of the runner user, mode 0700 | one key file of the runner user, mode 0600 | no key; the password must travel by a second channel |
| Customer install | present on most Linux; Gpg4win on Windows, GPG Suite on macOS | a download from the project page on every customer machine | zip is built in, openssl on most |
| Supply chain | shipped and signed by the AlmaLinux dnf repos (same trust as the OS, already reviewed in CLAUDE.md goal); old, very widely reviewed code | small modern tool; not in the AlmaLinux base (check EPEL 10 before relying on it); needs its own rule 6 review and a pinned release in wiki/inventory/dependencies.md | zip's old crypto is weak; openssl is in the OS |
| Customer effort | 3 commands, fingerprint check built in | 2 commands, key is one short line to paste | 1 command |
| Verdict | chosen | fallback if gpg is a problem for a customer | rejected: a shared password is not a drop |

Sources: GnuPG manual (gnupg.org/documentation), age specification and README (age-encryption.org), AlmaLinux wiki for the package source. Reddit: not checked (no access; a Reddit-query for r/sysadmin can be added on the PR if the manager wants community views).

## Choice
Option A, GnuPG with a dedicated key pair for the drop. Reason: no new third-party part (it is the distro package, signed and updated by dnf), the fingerprint check is a standard step customers can find help for, and the customer needs only one tool. age stays as the documented fallback; adopting it means a rule 6 review and a row in wiki/inventory/dependencies.md first.

Design points:
- One key pair per customer engagement, created on our server for that session by the runner user, in its own GnuPG home. The private key never leaves the server. The public key (an `.asc` file) and its fingerprint go to the customer.
- The fingerprint is given by a second channel, not in the same message as the key.
- The encrypted file goes to a drop folder owned by the runner user, mode 0600. It travels to us as ciphertext, so any upload path will do (decided in Open).
- A login is a short text file: provider, account, password or token, nothing else.

## Customer steps
Each step has the command (at most 38 columns), a Check and an Undo. `FPR` is the fingerprint we send.

1. Import our public key.
```
gpg --import drop-key.asc
```
Check: `gpg --fingerprint FPR` prints the same fingerprint we gave you by phone or a second channel. If it differs, stop and tell us.
Undo: `gpg --delete-keys FPR`

2. Write the login into a file.
```
nano login.txt
```
Check: `wc -c login.txt` shows more than 0 bytes. The file holds only the login lines we asked for.
Undo: `shred -u login.txt`

3. Encrypt it to our key.
```
gpg --armor --encrypt \
  --trust-model always \
  --recipient FPR login.txt
```
Check: `head -1 login.txt.asc` shows `-----BEGIN PGP MESSAGE-----`.
Undo: `rm login.txt.asc`

4. Delete the plain file now.
```
shred -u login.txt
```
Check: `ls login.txt` says no such file.
Undo: none needed; write the file again from step 2 if the encrypted copy is lost.

5. Send `login.txt.asc` to us by the agreed path. Then read us the first 8 characters of its hash.
```
sha256sum login.txt.asc | cut -c1-8
```
Check: we read back the same 8 characters.
Undo: tell us to delete the file; then `rm login.txt.asc` on your side.

6. After the session, change the provider password and revoke any token you made for us.

## Runner side
- Only the runner user can decrypt: the GnuPG home is mode 0700, the drop file 0600, both owned by the runner user. Workers, Claude's other sessions and the other service users get no read right (test: `sudo -u other cat` fails).
- Decrypt only into memory or a tmpfs file of the runner user (mode 0600), never to a repo, log or chat. The decrypted text goes to the browser session container through its own channel, as in the parent plan; the secret test of that plan applies.
- The private key passphrase is empty only if the keyring is on the runner's own 0700 home; otherwise the passphrase is entered by the user through gsu at session start. Decided in Open.
- Time box: the same default as the gsu path, 2 hours from the session start.

## Deletion
At the end of the time box, or on the stop button, root (not Claude, not the runner user) does all of:
1. Deletes the drop file and any tmpfs copy, with `shred -u` where the file system allows and a plain delete otherwise (on SSD and copy-on-write file systems shredding is not a guarantee, so the file system is encrypted at rest and the private key is also destroyed).
2. Deletes the engagement's key pair and GnuPG home, so a copy of the ciphertext that leaked can never be read.
3. Logs the deletion (time, file name, no content) in the audit log, and checks that the paths are gone.
4. Tells the customer to change the password (step 6 above).
The Deletion check in the future test: the files are absent, the key listing is empty, and the audit line exists.

## Open
Questions for the manager or the user:
- The upload path for the ciphertext: a one-time upload link, an e-mail attachment or a private GitHub issue attachment. Any works for secrecy; pick by customer effort. Not decided.
- Empty key passphrase on the runner's 0700 home versus a passphrase entered through gsu at session start: the second is safer, the first lets the runner start unattended.
- Windows customers: Gpg4win has a window instead of the commands; a second step list is needed before the first Windows customer.
- age as the fallback: needs its own rule 6 review and a pinned release first.
- Build cards after approval: key-pair script, drop folder and permissions, root deletion timer, a fake-customer end-to-end test.

## Phases
This plan is a design for approval, so no worker card comes from it yet. After the user or manager approves record 0251, the build cards are listed under Open (key-pair script, drop folder and permissions, root deletion timer, fake-customer end-to-end test).
