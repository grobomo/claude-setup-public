# 0331: workers open PRs as a GitHub App bot, PR-only
<!-- Index: 0331 Workers open PRs as a GitHub App bot || #4706, part of #397 and #1728 -->
Topics: security workers board-and-github

Status: proposed (step 1 of 6; no App exists yet). Supersedes [0004](0004-bot-github-account.md) (a bot user account; already superseded once by 0010). Keeps [0028](0028-machine-account-for-claude.md) (the one free machine account the terms allow).

## Context
Every worker PR today has the repo owner as its author, because workers push with the owner's login (0010). GitHub's rule "a PR needs an approving review from someone other than its author" therefore cannot hold a worker back: branch protection cannot tell a worker from the owner. We want a real, enforced gate: a worker can only propose (push a branch, open a PR); a separate identity approves; only then does the merge sweep merge (#397, #1728).

## Options
| Option | Problem |
|---|---|
| A. Second bot user account | The terms allow only one free machine account besides the personal one, and 0028 already uses it. It has a password and a long-lived token (a classic PAT reaches every repo it is invited to). |
| B. Fine-grained PAT of the machine account | Expires, must be renewed by a human, cannot be scoped to "PR only" as tightly as an App, and a leaked one lives until the expiry. |
| **C. GitHub App (chosen)** | One-time Create and Install by the user; a private key (pem) to guard; a small token minter to write. |

## Choice
C: a GitHub App owned by the user, installed on claude-setup-public only. Workers push and open PRs as `APP[bot]`, so the author is no longer the owner and the review rule bites.

Facts from the GitHub docs (read before the build cards; re-check each when building):
- An App bot has no password and cannot log in; it acts only through tokens minted from the App's private key ("About authentication with a GitHub App").
- An installation access token expires after 1 hour ("Generating an installation access token for a GitHub App"). A leaked token is short-lived; the pem is the asset to protect.
- The manifest flow (the user taps once to create the App with the permissions we list) returns a temporary code that must be exchanged within 1 hour ("Registering a GitHub App from a manifest"). The exchange must be done inside that window or the manifest is repeated.
- A PR author that is a bot is not the owner, so "required approving reviews" counts an approval from the owner or the auto reviewer ("About protected branches").

## Design
1. Permissions (the manifest asks for exactly these): Contents write, Pull requests write, Metadata read. Repository: claude-setup-public only. No Administration, no Workflows (so a worker still cannot push under `.github/workflows/`, as today), no Actions, no Secrets.
2. The pem lives in a 0600 file on the main host, owned by the service user. It is never printed, never in a transcript, never in the repo, never in the wiki. The App id and installation id are not secret but are kept outside the wiki (no personal details).
3. Token minter: one small script that signs a short JWT with the pem and exchanges it for an installation token limited to the listed permissions and the one repo. It serves only two callers: `git push` (via a credential helper) and `gh pr create`. It does not hand out a token for anything else (no merge, no review, no label, no issue write beyond what PR write implies). Workers never see the pem, only a token that dies in an hour.
4. Branch rule on main: 1 approving review required, from the auto reviewer via [tools/approve-pr](../../tools/approve-pr); stale approvals dismissed on a new push; required status checks (CI) must pass; the App is not in the bypass list and cannot approve its own PR.
5. Notification gate: the merge sweep keeps its 4 gates (self-merge-pr); the App's PRs also pass the new review rule. If the minter or the App is down, workers fall back to "no PR": they stop and flag, they do not fall back to the owner token.
6. The user's part is one silent Pending approval item (0330-style, one ask): tap Create from the manifest page, tap Install on the one repo, and the host stores the pem. No further user step.

## Review and research
- Rule 6 (review of any part used): the App is first-party GitHub. The minter is our own code (no third-party library is pulled in for signing beyond what the host already has); it gets the normal PR review and an entry in wiki/inventory/dependencies.md when it lands. Nothing third-party is adopted by this record.
- Rule 7 (Reddit, Stack Exchange): opinion, not evidence. Nothing in the Choice rests on it. The r/devops query "GitHub App installation token vs machine user account for CI bots" found no thread that compares the two directly; these are the related findings (opinion, from a broker summary):
  - Short-lived, narrowly scoped credentials beat stored ones: the top advice in the OIDC thread is to prefer OIDC over stored keys and to narrow the trust policy to one branch or Environment, not the whole repo. This matches our one-repo, three-permission, 1-hour-token design. Source: https://reddit.com/r/devops/comments/1w7lsrc/a_quick_guide_and_gotchas_for_github_oidc_and/
  - Traceability: one commenter advises naming each session after the job and run id. Worth copying when the minter logs a mint (build card 3): log the App id, run id and time, never the token.
  - Hijacked member accounts (about 4,800 in one reported campaign) could rewrite cloud trust policies and delete their own run logs. This supports not using a machine user with a long-lived token. The same thread says to audit GitHub Apps as well as PATs, to restrict the default GITHUB_TOKEN permissions and to rotate the underlying credential, because rotating one secret may not remove a new persistence path. Build card 6 should include an audit of installed Apps and deploy keys. The reports do not say how the accounts were taken. Source: https://reddit.com/r/devops/comments/1xvx8t2/wfxloot_what_the_stealer_leaves_behind_after_you/
  - Not relevant: a thread on Windows runners and one comment disputing thumbprint pinning (an AWS OIDC detail, not used here).

## Build cards (each needs the one before it)
1. This record (#4706).
2. Manifest page and the Pending approval item for the user's one-time Create and Install (needs a decision tap; user part).
3. Token minter and credential helper, with tests (no network in tests; a fake signer), pem path check 0600.
4. Switch `tools/push-and-open-pr` and the worker start path to the minted token; keep the owner token as the fallback only for the manager.
5. Branch rule on main (1 approving review, dismiss stale, required CI) applied by the manager with `gh api`; check `approve-pr` and the merge sweep against it on a test PR.
6. Live check, rollback note, and the wiki/howto page; remove the worker's use of the owner token from the worker environment.

## Why
The owner is the only author today, so no GitHub rule can separate "proposed" from "approved". An App gives a separate author without spending the second free account, its credentials are short-lived, and its reach is one repo with three permissions.

## Undo
Uninstall the App and remove the branch rule; workers go back to the owner token (0010). This record is reverted with the PR.
