# Lesson: pin a container image by digest of a tag older than 7 days, not `latest` (#151)
Topics: deploy-and-services security

`podman pull IMAGE:latest` gave a 2-day-old build, which breaks the 7-day cooldown in wiki/inventory/dependencies.md. List tags with dates from the Docker Hub tags API (`hub.docker.com/v2/repositories/OWNER/NAME/tags?ordering=last_updated`), pick the newest tag older than 7 days, and run it as `IMAGE@sha256:DIGEST` (the tag's manifest-list digest, not the per-arch one).

Also: a search engine that "returns results" can still be useless. SearXNG's brave engine returned 20+ titled hits per query with host-less `/go/v1/...` URLs. Check the URLs, not only the count.
