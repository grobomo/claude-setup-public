# Lesson: a tool-list test beats finding a missing tool in the container (#2014)
Topics: testing

The podman image lacked git, so two scenarios failed only under --container. Scan the harness for subprocess tool names and compare with the Containerfile install line in a plain host test: the gap fails in CI. Mutation: drop git from the line, the test fails. Limit: it sees only literal first list items, not tools called inside bash scripts.
