# Lesson: a registry's published quota is not the limit you hit; shared runner IPs hit a per-IP data limit first (#1369)

Topics: testing deploy-and-services

ECR Public documents 500 GB per month for anonymous pulls (decision 0089), yet CI failed with "Data limit exceeded" on 2026-12-18: the meter that bites is per source IP, and GitHub-hosted runners share IPs. Fix by pulling from a registry you control (a ghcr.io mirror made with `GITHUB_TOKEN`), pinned by digest, and guard with `tools/check-workflow-images --no-ecr`. A `container:` job pulls before any step runs, so caches and retries cannot help it.
