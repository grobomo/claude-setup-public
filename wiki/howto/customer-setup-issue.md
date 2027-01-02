# Customer setup issue: the opening text (#3611)
<!-- Index: Customer setup issue (#3611) || the opening text of a new customer's setup issue -->

Part of #1199. When a new customer signs up, we open one setup issue for them. This page holds the text to paste into it, so every customer gets the same wording. The steps the customer follows are in [customer-quickstart](customer-quickstart.md); the consent record is described in [new-customer-deploy](../plans/new-customer-deploy.md).

Replace OWNER with the GitHub owner name, and the words in capitals with the customer's values, before you open the issue.

## Give the customer a private place (#4405)
Each customer gets their own private repo, never a shared one ([decision 0304](../decisions/0304-customer-setup-repo.md)). Do this before Opening text. Replace USER with the customer's GitHub user name (ask for it; it is public) and CUSTOMER with a short name for them.

1. Make the repo (private, one per customer):
```
gh repo create OWNER/setup-CUSTOMER \
  --private --add-readme
```
Check: `gh repo view OWNER/setup-CUSTOMER --json isPrivate` says true.
Undo: `gh repo delete OWNER/setup-CUSTOMER` (asks to confirm).

2. Invite the customer:
```
R=repos/OWNER/setup-CUSTOMER
C=$R/collaborators/USER
gh api -X PUT "$C"
```
Check: the repo's Collaborators list shows USER as pending; the customer taps Accept on the e-mail or invite page.
Undo: remove the invite or the collaborator:
```
R=repos/OWNER/setup-CUSTOMER
C=$R/collaborators/USER
gh api -X DELETE "$C"
```

3. Open the setup issue in that repo with the text below, then send the customer its link. Check: the link opens for USER only (a signed-out browser shows 404). Undo: close the issue.

## Opening text
Paste this as the first post of the issue:
```
GitHub owner: OWNER
Version: 2

Welcome. Follow the quickstart, one
step at a time.
Quickstart: QUICKSTART_LINK
Before we start, read the terms and
risks page.
Terms: TERMS_LINK
To accept, write one comment:
I accept terms v2
(use the number after "Version:")
```
The first line is the one the customer needs in step 10 of the quickstart: they replace the word OWNER there with this name.

Replace QUICKSTART_LINK and TERMS_LINK, as with OWNER, by links to `wiki/howto/customer-quickstart.md` and `wiki/legal/terms-and-risks.md` in the public repo at a fixed commit, never `main` (a link to main can change under the customer). Take the terms page at a commit whose `Version:` line matches the block. Open both links in a signed-out browser first: each must show the page (#4569).

## Accepting the terms
The customer copies the line under `To accept, write one comment:` and posts it unchanged as one comment, `I accept terms vN` (N is the number after "Version:"). The quickstart tells them to copy it, never to build it (#4201); `tests/test_customer_terms_line.sh` feeds that line to the recorder. For an assisted run with a consent profile, the acceptance line is `I accept terms PROFILE vVERSION sha256:FIRST12` (inline, because it is longer than a phone box). PROFILE is the profile name, VERSION the version number and FIRST12 the first 12 characters of the file hash, all as the consent page shows them. The private log keeps the profile, the version and the full hash.

### Record the acceptance
USER is the customer's GitHub login. The tool reads the acceptance from the customer's own comment on their setup issue; you never type or paste the line. Run a box only after the customer has commented, and run it again later when no matching comment is found. You record it in the private log. LOG is a file outside the repo (never inside it, never a symlink); it is made with mode 0600, and an existing LOG that group or others can access is refused (fix it with `chmod 600`; #3934, #3948). ISSUE is the setup issue in the full form OWNER/setup-CUSTOMER#N (#4542): a bare #N is refused (exit 2), because two customers can both have an issue number 1 and their records must stay apart. A repeat adds nothing; a wrong line or a bad LOG exits 2.

For the terms line `I accept terms vN`:
```
tools/record-terms-acceptance \
  --issue ISSUE \
  --log /PRIVATE/LOG \
  --from USER
```
For the consent line, add the profile:
```
tools/record-consent-acceptance \
  --profile PROFILE \
  --issue ISSUE \
  --log /PRIVATE/LOG \
  --from USER
```

## When the customer is stuck
The customer writes one comment per stuck point, in this form:
```
Stuck at step N.
I saw this message, in my words:
WORDS
```
N is the step number, and WORDS describe the message in plain words. Do not paste keys, passwords or IP addresses in the comment. The `.pub` file is safe to share; the file without `.pub` never is. Each stuck point becomes one fix card.
To list them, run `tools/list-customer-stuck-points OWNER/REPO#N --card CARD`: it prints one JSON row per stuck comment (a comment with no step number is skipped with one line on stderr; IPv4 and IPv6 addresses print as [redacted], and a whole private key block (PEM from its first to its next PRIVATE KEY line, or to the end of the comment; PuTTY from its header to Private-MAC) becomes one [redacted]).

### Feed them to the planner (#4419)
The planner reads every setup issue listed in one private file, `~/.config/claude-setup/customer-setup-issues.txt` (outside the repo, mode 0600, not a symlink; a symlink or a group- or world-writable file is refused). Add one line per customer when you open their issue:
```
OWNER/setup-CUSTOMER#N CARD
```
CARD is the parent card number. The planner clock job runs `tools/list-customer-stuck-points --from` that file each minute, so each stuck comment becomes a fix card draft with no hand work. A missing file means no customers yet. The repo names stay in the private file, never in the public repo.

## Assisted run: the lines you send back
In an assisted run you send back two lines, one after each part. ID is your server ID and HASH12 is 12 characters, both as we show them:
```
survey ok ID HASH12
change done ID HASH12
```
1. Read the survey summary. Check that it names your server ID, IP and hostname. If one is wrong, do not send the line; write a stuck comment instead.
2. Send the `survey ok` line back unchanged, before any change session.
3. After the change session, send the `change done` line back the same way.

A survey line with one changed character stops the change session with nothing done (the runner exits 2).

## Where it lives
A filled setup issue lives in the private place per customer, never the public repo: their own private repo (see the part above), not the board. This page holds only the empty form, with placeholders.
