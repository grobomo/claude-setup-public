# Lesson: to stop tool drift, pin the side that is easier to move, and make the other side say when it drifts (#329)

CI's shellcheck came from the runner image (0.11.0, moves without notice); the server's comes from EPEL (0.10.0, signed, updated by dnf). Pinning both to 0.11 would have meant a hand-installed binary on the server. Pinning CI to the server's version changed only one CI step and kept the distro package.

- **Lesson:** a "latest" tool on a hosted runner is a moving dependency, like an unpinned package. Pin it (version + sha256) in one file that both sides read.
- **Lesson:** the pin alone is not enough: the server package will update later. A check that compares the local version with the pin (here a WARN line in `tools/ship --plan`) turns silent drift into one visible line.
- Gotcha: GitHub's release assets only carry a `digest` for newer uploads (v0.11.0 has one, v0.10.0 not). Without it the hash is trust on first use; say so in the decision record.

Check: `tools/ship --plan` with a changed .sh prints `ok   shellcheck 0.10.0 = CI pin`; the CI log's `shellcheck --version` step prints `version: 0.10.0`.
