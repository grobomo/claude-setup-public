#!/usr/bin/env bash
# Run SearXNG rootless, read-only, no capabilities, on 127.0.0.1 only (#151).
# Usage: run-searxng.sh CONFIG_DIR   (CONFIG_DIR holds settings.yml, see settings.yml here)
set -euo pipefail
DIGEST=sha256:2b47da01dfc34514f5ccd2f1e20e0577393ab357647e1aeeef3154b8b34275e7  # 2026.12.20-7338ddb46
cfg=${1:?config dir}
exec podman run -d --name searxng --read-only --tmpfs /tmp --tmpfs /var/cache/searxng \
  --cap-drop=ALL --security-opt no-new-privileges -p 127.0.0.1:"${PORT:-18151}":8080 \
  -v "$cfg":/etc/searxng:ro,Z docker.io/searxng/searxng@"$DIGEST"
