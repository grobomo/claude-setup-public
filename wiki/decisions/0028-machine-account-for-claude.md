# 0028: Claude posts as its own GitHub machine account
<!-- Index: 0028: Claude posts as its own GitHub machine account -->

Status: accepted 2026-12-08 (user chose option 1 on claude-comms#6).

## Context
Claude posts with the user's own GitHub token. GitHub never notifies
a user about their own activity, so nothing Claude posts reaches the
user's phone (gsu requests, SSH-login alerts, replies). It also means
Claude holds a token with access to all of the user's repos.

## Options
1. A machine account for Claude (GitHub terms: a machine account
   is for automated tasks only; the human owner is responsible).
2. Pushover push app (paid, third party, new app).
3. GitHub email for "your own updates" (noisy).

## Choice: 1
- Posts come from another sender, so GitHub Mobile pushes them.
- Least privilege: the account sees only the repos and the project
  it is invited to.

## Details (verified in GitHub docs, 2026-12-08)
- Token type: **classic**, scopes `repo` + `project` (+ `workflow`
  only if Claude pushes workflow files). Fine-grained tokens cannot
  contribute to repos where the user is only a collaborator, nor
  reach user-owned Projects (docs: "Managing your personal access
  tokens", known limitations).
- `repo` covers every repo the account can reach; that is only the
  invited ones, so the reach stays narrow.
- The token lives in a separate gh config (`GH_CONFIG_DIR`), so the
  user's own login stays untouched until the switch is tested.
- Expiry 90 days; Claude sets a reminder 10 days before.
- The user pastes the token in their own shell; it never appears in
  Claude's transcript.

Sources:
- https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens
- https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/scopes-for-oauth-apps
- https://docs.github.com/en/issues/planning-and-tracking-with-projects/managing-your-project/managing-access-to-your-projects
- https://docs.github.com/en/site-policy/github-terms/github-terms-of-service (section "Account Terms": machine accounts; checked 2026-12-08)

Update 2026-12-08: parked until 2027-03 at the user's request (no phone
notifications wanted for now); card claude-comms#67.
