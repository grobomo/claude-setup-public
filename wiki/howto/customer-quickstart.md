# Customer quickstart: set up Claude on your own server (#1203)
<!-- Index: Customer quickstart (#1203) || set up Claude on your own server, step by step -->

Read [the terms and risks](../legal/terms-and-risks.md) first. Setup starts only after you accept them.

The Claude in this guide is your own: it runs on your server under your account. Your server never joins our fleet: no inventory entry, no admin key, no log forwarding to us. Only if you ask in writing.

## What you get
- Claude Code on your own VPS, set up the same way as ours: a normal user, key-only login, a hardening scan before and after.
- It can run commands as that user, edit files, and install packages you approve.
- It cannot touch your provider account, billing or other servers.

## What it costs
- A VPS from your provider: a small one (2 CPU, 4 GB RAM) is enough.
- A Claude plan or API key from Anthropic, billed to you.
- Your time: about one hour.

## Data flows
Data flow: GitHub (your repos, your account)
Data flow: Anthropic API (your prompts and files Claude reads)
Data flow: log forwarding (off by default, only if you ask)

## Checklist
- A VPS you own, with root or sudo access.
- A GitHub account.
- A Claude account.
- An ssh app on your phone.
- A backup of anything on the VPS you care about.

## Steps
Each step: the command, what it does, a check, an undo. Long steps live in [set-up-new-vps](set-up-new-vps.md); this page links, it does not copy.

### Step 1: make a key on your phone
```
ssh-keygen -t ed25519 -f ~/.ssh/vps
```
Does: makes a login key pair.
Check: `ls ~/.ssh/vps.pub` lists the file.
Undo: `rm ~/.ssh/vps ~/.ssh/vps.pub`

### Step 2: first login
<!-- ci-skip: needs a real VPS -->
```
ssh -i ~/.ssh/vps USER@SERVER
```
Does: logs in with the key (see set-up-new-vps, "first contact").
Check: you get a shell prompt.
Undo: type `exit`.

### Step 3: install Claude Code
```
U=https://claude.ai/install.sh
curl -fsSL $U -o i.sh
less i.sh
bash i.sh
```
Does: downloads the installer, lets you read it, then runs it.
Check: `claude --version` prints a version.
Undo: `rm -rf ~/.local/bin/claude ~/.local/share/claude`

### Step 4: harden the server
<!-- ci-skip: needs a Claude account and a real VPS -->
```
claude "follow set-up-new-vps"
```
Does: your Claude follows [set-up-new-vps](set-up-new-vps.md): dry run first, then the real run.
Check: the scan score after is better than before.
Undo: the guide's rollback section; your backup.

## Get help
Open an issue on your setup issue page and describe the step number and the message you saw. Do not paste keys or passwords.

## Uninstall
```
rm -rf ~/.local/bin/claude
rm -rf ~/.local/share/claude
rm -rf ~/.claude
rm -f ~/.ssh/vps ~/.ssh/vps.pub
```
Does: removes Claude Code, its settings and the key.
Check: `command -v claude` prints nothing.
Undo: none; reinstall from step 3.

## For maintainers: the CI check (#1206)
`tools/run-quickstart-blocks` runs every command block above, in order, in one shell with a throwaway HOME. A block preceded by `<!-- ci-skip: REASON -->` is skipped (needs a real VPS or account). CI runs it on AlmaLinux 10 and Debian 12 containers.
