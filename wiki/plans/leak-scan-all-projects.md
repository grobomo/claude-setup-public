# Plan: one leak scan for all projects (#205)
<!-- Index: One leak scan for all projects (#205) || building -->

Status: building: reusable workflow `scan-for-leaks.yml` and `tools/check-file-modes` built (#205, 2026-12-12); daily local run built as `modules/monitoring/leak-scan/scan-all-repos-for-leaks.py` + timer (#205 ship 1; the name `tools/scan-all-repos` was never used, checked #1026); it files one P1 board card on findings, and Haiku's first look at them goes on that card as one comment (#1109; on the card, not a Health comment, so review and findings stay together); rollout to other repos and trufflehog (parked) unverified.

Ask (user, #166 -> #205): "Build a CI scan (using agents for relevant tasks) for leaks that we can use in all projects and make sure this one doesn't leak any sensitive data to public GitHub repo or unintended users on filesystem."

Builds on [pii-scan-ci.md](pii-scan-ci.md) (card #51, done) and decision [0021](../decisions/0021-gitleaks-in-ci.md). That plan left "all projects" open; this closes it.

## Facts (checked 2026-12-11)
- This repo already has: `tools/scan-for-private-data.py` (deny-list + patterns), a pinned gitleaks binary step (SHA-256 checked, not the gitleaks Action), both in `.github/workflows/scan-private-data.yml`, and the local Haiku privacy review in `tools/ship --plan`.
- Other repos Claude owns: only `ssh-key-login-setup` (public) per [inventory/projects.md](../inventory/projects.md). It has no leak scan today.
- GitHub (official): a public repo can only call reusable workflows in public repos; a private caller can call private ones only if the called repo's Settings > Actions > General > Access allows it. Ref format `owner/repo/.github/workflows/f.yml@SHA`; "Using the commit SHA is the safest option". `secrets: inherit` is documented only for org/enterprise, so pass secrets by name. Sources: [reusing workflows (reference)](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations), [how-to](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows).
- gitleaks-action v2 needs a paid/registered license key for org repos (free for user accounts) and is no longer MIT. Calling the MIT binary directly avoids that. Sources: [gitleaks-action README v2.3.9](https://raw.githubusercontent.com/gitleaks/gitleaks-action/v2.3.9/README.md), [releases](https://github.com/gitleaks/gitleaks-action/releases?page=3).
- Filesystem: home is mode 700, so other users (claude2 too) cannot enter it. But 6 `*.env` files in `~/.config/claude-setup/` are mode 644 and the dir is 755: safe only because of the home mode. One `chmod` on home would expose them.

## Community opinion (not official docs)
Reddit [r/devsecops 1](https://reddit.com/r/devsecops/comments/1csvovc/which_is_the_best_open_source_tool_for_secret/), [2](https://reddit.com/r/devsecops/comments/1np3svv/secret_scanning/): gitleaks for fast PR/CI gates (the gitleaks author says so too); trufflehog for history sweeps and checking whether a secret is live; several run both; neither catches plain `Key = "text"` without custom rules; test with realistic secrets. Blogs agree: [appsecsanta](https://appsecsanta.com/gitleaks-vs-trufflehog), [jit.io](https://www.jit.io/blog/trufflehog-vs-gitleaks-a-detailed-comparison-of-secret-scanning-tools), [trunk.io](https://trunk.io/learn/gitleaks-vs-trufflehog-comparing-secret-scanning-tools).

Existing projects (web search "+github"): [oss-security-scan](https://awesome.ecosyste.ms/projects/github.com%2Fcreatornader%2Foss-security-scan) (reusable: gitleaks + trufflehog + osv, pinned gitleaks binary), [security-guardrails](https://awesome.ecosyste.ms/projects/github.com%2Fgarretpatten%2Fsecurity-guardrails), [Argus](https://huntridge-labs.github.io/argus/1.1.0/workflows/scanner-gitleaks/). All few stars and none has a private deny-list, which is our main need. Decision: copy the pattern (reusable workflow, pinned binary), not the projects.

## Design
1. **Reusable workflow** `.github/workflows/scan-for-leaks.yml` (`on: workflow_call`) in this repo. It is published to the public copy, so every repo (public or private) can call it there, pinned by SHA:
   ```
   jobs:
     leaks:
       uses: USER/claude-setup-public/
         .github/workflows/
         scan-for-leaks.yml@SHA
       secrets:
         denylist: ${{
           secrets.PII_DENYLIST }}
   ```
   (one line in the real file; split here for the phone.)
2. It runs three steps: our deny-list scanner (fetched from the same pinned SHA), gitleaks on files, and gitleaks on full history (`fetch-depth: 0`, `gitleaks git`) so an old commit with a leak is found too.
3. This repo's `scan-private-data.yml` becomes a caller of it (same scan, one copy of the logic).
4. **trufflehog**: not now. Weekly verified-only history sweep is a later step after a rule-6 review; noted in Open.
5. **Agents**: the Haiku privacy review stays local in `tools/ship --plan` (no API credits for CI, decision in pii-scan-ci.md). New: `tools/scan-all-repos` (built as `modules/monitoring/leak-scan/scan-all-repos-for-leaks.py`, #1026) runs the reusable checks locally over every repo in inventory/projects.md once a day, and the Haiku review reads only its findings (cheap) and posts one Health comment if any.
6. **Filesystem check** `tools/check-file-modes`: home 700; `~/.config/claude-setup` 700; every `*.env`, token and deny-list file 600; nothing world-writable under the repo. Runs in the daily job and in the #166 health checks (5m list). Fix mode: prints the `chmod` lines, does not run them unless `--fix`.
7. Rollout (#205): ssh-key-login-setup first (public, most exposed), then this repo; private repos (claude-setup-private, claude-comms) get the token scan only (gitleaks), no deny-list, since they hold real names by design. ssh-key-login-setup needs its own `PII_DENYLIST` secret, set by me with `gh secret set` from the local deny-list file; value never printed.

## Tests
- Reusable workflow: a test repo branch with a planted fake token and a planted deny-list word must fail; a clean tree must pass. Planted secret in an OLD commit, removed in HEAD: history scan must fail.
- check-file-modes: temp dir with a 644 `x.env` -> exit 1 and the chmod line; 600 -> exit 0; `--fix` sets 600.
- Mutants: drop the history step; skip `*.env` in the mode check; ignore a missing deny-list.

## Install
Code and workflows only. The one server change: `chmod 700 ~/.config/claude-setup` and `chmod 600` the env files (changelog row). No new packages.

## Undo
Revert the commit; callers fall back to the old per-repo job (kept until the new one is green twice).

## Open
- Add trufflehog weekly verified sweep? Needs rule-6 review. Default: later.
- Set `PII_DENYLIST` on ssh-key-login-setup? This adds a secret to a public repo's settings (secrets are not readable from forks/PRs). Default: yes.

## Phases

Left out: rollout to ssh-key-login-setup (needs a repo secret set by the user's token), and trufflehog (parked, needs a rule-6 review).

1. Reusable workflow scan-for-leaks.yml (built: #205)
2. tools/check-file-modes (built: #205)
3. Daily local scan of all repos (built: #1026)
4. scan-private-data.yml calls the reusable workflow (built: #205)
5. Haiku review of the daily scan findings (step 5 above); posts one comment only when there are findings (built: #1109)
