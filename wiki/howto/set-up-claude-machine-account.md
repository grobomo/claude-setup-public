# Set up a GitHub machine account for Claude
<!-- Index: GitHub machine account for Claude || phone pushes for Claude posts (#6) -->

Why: GitHub never notifies you about your own activity, so posts
made with your token never reach your phone. A second account fixes
that. Decision: [0028](../decisions/0028-machine-account-for-claude.md).

Placeholders: `OWNER` = your account, `MACHINE` = the new one.

## 1. You: create the account (phone browser)
1. Log out (or use a private tab): https://github.com/signup
2. Username: e.g. `OWNER-claude`. Email: a new address or a
   plus-alias of your own (Gmail: add "+claude" before the "@").
3. Turn on 2FA if GitHub asks (an authenticator app).

## 2. You: make a classic token (as MACHINE)
Settings -> Developer settings -> Personal access tokens ->
Tokens (classic) -> Generate new token (classic).
- Note: `claude server`
- Expiration: 90 days
- Scopes: `repo`, `project`. Nothing else.
Copy the token. Do not paste it into chat.

Why classic: fine-grained tokens cannot work on repos where the
account is only a collaborator, nor on user-owned Projects.

## 3. You: log it in on the server (your shell)
Each line is one command:

    D=~/.config/gh-claude
    mkdir -p $D
    chmod 700 $D
    GH_CONFIG_DIR=$D gh auth login

Answers: GitHub.com -> HTTPS -> No (git) -> Paste an
authentication token -> paste. Check:

    GH_CONFIG_DIR=$D gh auth status

It should say "Logged in ... account MACHINE".

## 4. Claude: invites and switch-over
- Invites MACHINE to the repos (write) and the project (write),
  using your login; accepts them with MACHINE's login.
- Test post from MACHINE; you confirm the phone push arrived.
- Then switches the posting tools to `GH_CONFIG_DIR`, and sets a
  token-expiry reminder 10 days ahead.

## Undo
Remove MACHINE from the repos and project; delete the token
(MACHINE Settings); `rm -r ~/.config/gh-claude`.
