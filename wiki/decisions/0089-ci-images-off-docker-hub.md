# 0089: CI pulls base images from quay.io and ECR Public, not Docker Hub (#866)
<!-- Index: 0089: CI pulls base images from quay.io and ECR Public, not Docker Hub (#866) || proposed -->

Status: superseded by [0120](0120-ci-images-from-ghcr-mirror.md) (#3402 backlog sweep; in part where the newer record says so); was proposed.

## Context
Since about 20:54 UTC on 2026-12-16 every CI job that pulls `almalinux`, `debian` or `alpine` from Docker Hub fails. The job log of run 49900969933 (PR 617) shows both `docker pull alpine:3.20` -> "authentication required - incorrect username or password" (3 retries) and `docker run ... almalinux:10.2` -> "failed to fetch oauth token ... 429 Too Many Requests". Every container job fails on every PR and on main.

Docker documents a limit of 100 anonymous pulls per 6 hours per IPv4 address or IPv6 /64 (https://docs.docker.com/docker-hub/usage/pulls/). GitHub-hosted runners share IPs, and no official Docker or GitHub page found says they are exempt. A vendor blog (blacksmith.sh) and a Docker forum thread claim an unpublished GitHub-Docker deal. That is hearsay, and today's failures show it no longer protects us.

## Options
1. Log in to Docker Hub in CI (docker/login-action + a token secret). Docker's own advice, but it needs an account and a secret (a user decision), and the limit is still per IP. Fork PRs also get no secrets.
2. Use mirror.gcr.io (Google's cache of popular Docker Hub images). Google says "there is no guarantee that a specific image will remain cached" (https://cloud.google.com/artifact-registry/docs/pull-cached-dockerhub-images). A cache miss would fail the same way.
3. Pull each image from a registry its publisher maintains, with no login:
   - AlmaLinux: `quay.io/almalinuxorg/almalinux` (and `quay.io/almalinuxorg/10-init`). Quay is one of the AlmaLinux project's own registries, next to Docker Hub and ghcr.io (https://wiki.almalinux.org/containers/docker-images).
   - Debian, Alpine: `public.ecr.aws/docker/library/*`. These are Docker Official Images, published on Amazon ECR Public by Docker (https://www.docker.com/blog/news-from-aws-reinvent-docker-official-images-on-amazon-ecr-public/).
4. Copy the images into our own ghcr.io once and pull from there. No third-party limit, but we would have to keep the copies updated ourselves.

## Choice
Option 3, with the same tags as before (`10`, `10.2`, `12`, `3.20`). The digest pin of `10-init` is kept: quay.io serves the same digest, so the content is the same bytes.

## Why
- No secret, no account, same publishers as before (AlmaLinux; Docker Official Images).
- Checked from this server on 2026-12-16 with anonymous registry API requests: `quay.io/almalinuxorg/almalinux:{10,10.2,10.3}`, `quay.io/almalinuxorg/10-init@sha256:23e9719...`, `public.ecr.aws/docker/library/debian:12` and `alpine:3.20` all answer HTTP 200.
- ECR Public limits for anonymous pulls are 1 pull per second and 500 GB per month (https://docs.aws.amazon.com/AmazonECR/latest/public/public-service-quotas.html). Our jobs start on separate runners, and the runner retries a failed pull, so this is enough for our CI.
- Tags, not digests, for the moving images: the `updates` job needs a real older point release (`10.2`), and the other jobs should test against current security fixes. Digest pinning stays the existing "todo" in the dependency inventory.
- Community: a GitHub Community discussion (130794) reports 429s on hosted runners, so the limit does apply (community opinion, not official docs). Reddit: asked via broker (#866 PR).

## Guard
`tools/check-workflow-images` fails if a workflow names an image without a registry host (or names docker.io outright). `tests/test_check_workflow_images.sh` runs it on `.github/workflows`.

## Undo
Change the image names back to the bare names. Nothing else depends on the registry.

## Limits
- `modules/hardening/ssh/.github/workflows/test.yml` belongs to the standalone ssh-key-login-setup repo and does not run here, so this change leaves it alone. Fix it there the same way (it also uses `fedora:latest`: `quay.io/fedora/fedora:latest`, HTTP 200 on 2026-12-16).
- Container builds on the server (`modules/browsing/Containerfile`, `modules/video-frames/Containerfile`) still use docker.io with a digest pin. Local podman pulls are rare and were not failing.
- Workers cannot push `.github/workflows` (lesson 337), so the manager applies the workflow part of this change.
