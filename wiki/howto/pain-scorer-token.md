# Make the pain scorer's read-only GitHub token
<!-- Index: Pain scorer token || phone steps: read-only token on one repo, then the gsu step (#3703, part of #1728) -->
Topics: deploy-and-services

Source: #3703, modules/pain/scorer/install-scorer-token.sh, wiki/queue/3703.steps.

The scorer only reads GitHub. Give it a fine-grained token that can read one repo and nothing else. You paste it once, on the approval screen; it is never shown or stored anywhere else.

## 1. Create the token
In GitHub: Settings, Developer settings, Fine-grained tokens, Generate new token. Name it `pain-scorer`. Pick 90 days. Under Repository access choose Only select repositories, and tick the one repo. Under Permissions set Contents, Issues and Pull requests to Read-only; leave the rest at No access. Copy the token (starts `github_pat_`).

Check: the summary lists one repo and only Read-only permissions.
Undo: delete the token on the same page.

## 2. Approve the card
Open the approval queue and tap the card for #3703. When asked, paste the token and press Enter. Nothing shows while you paste.

Check: the run prints `written: /etc/credstore/pain-scorer-github` and no token text.
Undo: re-run the card with a new token; a bad paste writes nothing and keeps the old file.

## 3. Check the file
The queue check lists the file.

Check: mode `-rw-------`, owner root.
Undo: revoke the token (step 1), then delete the file:
```
rm /etc/credstore/pain-scorer-github
```
