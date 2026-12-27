# .github: CI workflows and review rules

What each file in this folder does and when it runs. `tests/test_readmes_name_their_parts.sh` fails when a file here is not named below (#2389), so add a line when you add a file.

## Review and PR files

- `CODEOWNERS` -- protected paths, tier S (security boundary). `tools/check-protected-paths` reads it from main; a PR that touches one is never self-merged. Also GitHub's "review from code owners" rule (wiki/howto/protect-guard-paths.md).
- `protected-tier-p` -- protected paths, tier P (process tools, #1552). Same syntax as CODEOWNERS, read by the same checker.
- `pull_request_template.md` -- the body a new PR starts with: Plan, Live check, How to test.

## Workflows (workflows/)

- `console-runner-real.yml` -- runs Part B of the console runner driver test with real Playwright and Chrome; a skip fails (#1501). On PRs that touch the runner, or by hand.
- `apply-pending-approvals.yml` -- applies the queued fleet requests in wiki/queue/deploy-requests.json (#453). Manual start only.
- `check-flip-live.yml` -- a PR labeled flip-live may change only the one mode line (#1212). On PR open, push, label.
- `check-heartbeat.yml` -- dead man's switch: alerts when the server heartbeat is too old (#46). Every 3 h, or by hand.
- `check-wiki.yml` -- every wiki page is in the index and every relative link resolves. On PRs and main pushes that touch docs or code.
- `deploy-fleet.yml` -- runs vps-builder against the fleet hosts (#68). Manual start only; dry run unless apply is set.
- `lint-live-check.yml` -- refuses a bad "Live check:" line in the PR body (#1306). On PR open, edit, push.
- `local-tests.yml` -- runs the local tests mapped to the files a PR changes (#764). On every PR.
- `mirror-ci-images.yml` -- copies the pinned CI base images to ghcr.io (#1369). By hand, or when this file changes on main.
- `publish-wiki-pages.yml` -- builds the wiki site on GitHub Pages (#69). On main pushes to wiki or the viewer, or by hand.
- `quickstart-ci.yml` -- runs every command block of the customer quickstart on its distros (#1206). On PRs that touch it, or by hand.
- `scan-for-leaks.yml` -- reusable leak scan other repos call (#205). Only via workflow_call.
- `scan-private-data.yml` -- private-data and secret scan (#51). On every push, or by hand.
- `sign-log-cert.yml` -- signs a host's log certificate request with the fleet CA (#68). Manual start, the user approves.
- `take-screenshots.yml` -- phone-size comms-app screenshots for visual QA (#92). Every main push, comms-app PRs, by hand.
- `test-modules.yml` -- module tests, each job only when its module changes. On matching pushes, daily full run, by hand.
- `vps-idempotence.yml` -- applies the VPS roles twice and fails if the second run changes anything (#1274). On vps-builder PRs and main pushes.
