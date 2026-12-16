# Lesson: a bare image name like `alpine:3.20` means anonymous Docker Hub; name the registry host so one outside limit cannot stop all of CI (#866)

On 2026-12-16 from about 20:54 UTC every container job failed at "Initialize containers": `docker pull alpine:3.20` -> "authentication required - incorrect username or password", and `docker run almalinux:10.2` -> "failed to fetch oauth token ... 429 Too Many Requests" (run 49900969933). Nothing in our repo had changed. A short name has no host, so Docker fills in `docker.io/library/`, and Docker Hub limits anonymous pulls per IP (100 per 6 h, https://docs.docker.com/docker-hub/usage/pulls/). GitHub runners share IPs.

The fix needs no secret: pull each image from a registry its publisher runs. AlmaLinux publishes to `quay.io/almalinuxorg/`. Docker publishes its official images (debian, alpine) to `public.ecr.aws/docker/library/` as well. Decision [0089](../decisions/0089-ci-images-off-docker-hub.md).

Two details:
- A digest pin carries over between registries. `quay.io/almalinuxorg/10-init@sha256:23e9719...` answered 200, the same digest as on Docker Hub, so the content is byte-identical and the pin stays valid.
- Check a tag before switching. An anonymous manifest request is enough: fetch a token (`https://quay.io/v2/auth?service=quay.io&scope=repository:NAME:pull`, or `https://public.ecr.aws/token/`), then `curl -I` on `https://HOST/v2/NAME/manifests/TAG` with that bearer token and an `Accept:` for image indexes. 200 means the tag exists.

Also: a guard test that scans `.github/workflows` fails until the workflow change lands, and a worker cannot push that change (lesson 337). For mutation checks, apply the saved workflow diff to the tree first, otherwise every mutant looks "caught".

Check: `tools/check-workflow-images` (run by `tests/test_check_workflow_images.sh`) prints every workflow image without a registry host.
