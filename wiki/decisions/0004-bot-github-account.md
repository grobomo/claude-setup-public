# 0004 Claude gets its own GitHub account
<!-- Index: 0004 Claude gets its own GitHub account || (superseded by 0010) -->

Date: 2026-12-05. Status: superseded by [0010](0010-github-account.md) on 2026-12-06.

## Context

Claude needs GitHub access (decision 0001). It could log in as the user, or as a separate
"machine account".

## Options

| Option | Problem |
|---|---|
| User's account | Claude's comments show the user's name, so user instructions and Claude replies look identical. The rule "only act on the user's comments" cannot work. The token reaches every repo the user has. |
| **Separate machine account (chosen)** | The user invites it to each project repo, which is one extra step per project. |

## Decision

Create one free machine account for Claude. The user creates each project repo under their
own account and invites the machine account as a collaborator with write access. The user
keeps sole merge rights in practice by reviewing PRs.

## Why

- Clear audit trail: every action shows who did it.
- Limited reach: the token only reaches repos the user has shared.
- Allowed: "You may maintain no more than one free machine account in addition to your free
  Personal Account." The user "is ultimately responsible for the machine's actions."
  (https://docs.github.com/en/site-policy/github-terms/github-terms-of-service, section B.3,
  read 2026-12-05)

## Consequences

- The machine account cannot create repos under the user's account. New project = user
  creates the repo and invites the bot (to be scripted as one command).
- The machine account needs its own email address and should have 2FA turned on.
