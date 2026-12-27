# 0120: CI pulls debian and alpine from a ghcr.io mirror, pinned by digest (#1369)
<!-- Index: 0120 CI pulls debian and alpine from a ghcr.io mirror, pinned by digest (#1369) || proposed -->

Topics: testing deploy-and-services
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, .github/workflows/test-modules.yml:141); was proposed

## Context
Since 2026-12-18 00:00 CST, 2 of 8 failed CI runs failed only on "Error response from daemon: error from registry: Data limit exceeded" while pulling `public.ecr.aws/docker/library/debian:12` (run 50270812172, PR 1047). A re-run passed. This is the root of #1164. Decision 0089 (#866) moved the images off Docker Hub to ECR Public; ECR Public meters anonymous pulls by data per source IP, and GitHub-hosted runners share IPs. The update-branch flood (#1357) multiplied the pulls. The numbers in 0089 (500 GB per month) are the account-wide quota; the failure shows a per-IP data limit applies first.

## Options
1. Mirror the pinned images into ghcr.io (a workflow copies them with `GITHUB_TOKEN`), pull from there. No new secret. Pulls of a public ghcr.io package are not metered for CI.
2. `actions/cache` of `docker save` tarballs. A job with `container:` pulls its image before any step runs, so the cache cannot help there; every such job would have to become `docker load` plus `docker run`. Big change, and a cold cache pulls anonymously anyway.
3. Retry with backoff across two registries. Also impossible for `container:` jobs (the runner pulls, we cannot fall back), and it only hides the limit.
4. Log in to ECR or Docker Hub: needs an account and a secret (a user decision); fork PRs get no secrets.

## Choice
Option 1. `.github/workflows/mirror-ci-images.yml` (manual and on change) copies `debian` and `alpine` from ECR Public by digest to `ghcr.io/OWNER/ci-mirror/NAME` with `docker buildx imagetools create`, then checks the digest is unchanged. Jobs name `ghcr.io/${{ github.repository_owner }}/ci-mirror/NAME@sha256:DIGEST`. The AlmaLinux images stay on quay.io (not limited so far; same as 0089).

## Why
- Only `GITHUB_TOKEN` with `packages: write` on the mirror job; consumers need no login once the package is public.
- A digest copy keeps the same bytes, so the pin is the same digest as ECR serves. The pin also answers the "pin by digest" todo in the dependency inventory. To bump, change the digest in the mirror workflow and in the jobs (one sed).
- The mirror pulls from ECR only when its inputs change, a few times a month instead of per job.
- `tools/check-workflow-images --no-ecr` (test 13 in `tests/test_check_workflow_images.sh`, active once the mirror workflow exists) fails if any workflow names `public.ecr.aws` again.
- Research: Docker and AWS docs for the limits (0089 sources); GitHub docs say a package pushed by a workflow is private until its visibility is changed. Reddit: asked via broker.

## Needs a human once
After the first mirror run, set each package (`ci-mirror/debian`, `ci-mirror/alpine`) to public in the package settings. Until then pulls fail with "denied", so apply the job edits only after this.

## Undo
Point the images back at `public.ecr.aws/docker/library/...` and delete the mirror workflow.

## Limits
- Workers cannot push `.github/workflows` (lesson 337), so the manager applies the workflow part (see the PR).
- A digest pin means no automatic security updates for debian and alpine in CI; bump by hand.
