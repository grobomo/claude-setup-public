# 0312: Browser URL allow list per role, enforced by a proxy and an nftables rule (#4437)
<!-- Index: 0312: Browser URL allow list per role (#4437) || proposed, part of #1728 -->
Topics: security

Status: proposed 2026-12-30 (needs the manager to apply the gsu steps; the first list is data and safe to merge).

## Context
A worker's browser can follow any link on a page, so a page with hidden instructions (prompt injection) could send it, or data it holds, to any site. An allow list inside the browser (flags, extension, policy) is code the same process can change, so it is not a barrier. The barrier must sit outside the browser and the worker's own user rights (same reasoning as [decision 0045](0045-user-presses-buy.md)).

## Options
a) Browser policy / extension allow list: easy, but inside the thing being constrained.
b) A filtering proxy per worker (squid or tinyproxy from the distro repo) listening on loopback, plus an nftables `meta skuid` rule that drops all the worker uid's egress except to its proxy. The proxy holds the per-role list and logs denials.
c) nftables by IP only: sites sit behind changing CDN addresses, and it cannot match a URL or origin or log a reason.
d) A separate network namespace or VM per worker: strongest, but much more to build and run.

## Choice
b. Proxy: squid (in the base AlmaLinux repo; ACL `dstdomain`/`port` from the role file, `http_access deny all` last, access log kept). tinyproxy is the fallback if squid is too heavy; its `FilterDefaultDeny` with a host regex file gives the same result for origins without TLS inspection.

Note on HTTPS: the proxy sees only host and port (CONNECT), not the path, so the list is per origin. That matches the list format. No TLS interception: it would need a CA the browser trusts, which is a bigger risk than it removes.

## Why
- The rule is checked by the kernel and by a process the worker uid cannot edit, so a tricked browser cannot lift it.
- Distro packages are signed and updated by dnf: no new third party to pin (rule 6). Squid and tinyproxy are long-lived, widely used; vetting is the dnf signature plus `dnf info` source repo; add the version to wiki/inventory/dependencies.md when installed.
- Denials are logged by the proxy, so a blocked attempt is visible.

## Research (rule 7)
- Reddit: not reachable from a worker; asked via broker (query in the PR body).
- Server Fault / web: the common answer for "restrict one user's outbound traffic" is the nftables `meta skuid` match (nft wiki, "Matching packet metainformation") with a proxy as the only allowed destination, which is option b. Squid documents `dstdomain` ACLs with `http_access deny all` (squid-cache.org configuration reference). RHEL 10 docs (docs.redhat.com, "Configuring and managing networking: nftables") cover the rule syntax. Web search "squid per user allow list github" shows many such configs; none needed.
- Limits found: skuid works for locally generated traffic only, so the browser must not run in a container with its own network namespace unless the rule is applied there.

## Consequences
- First list: `modules/browsing/allow-lists/worker.txt` (this app only). One file per role.
- Root steps are in `modules/browsing/gsu-browser-egress-steps.md`; it goes to Pending approval. Until applied, nothing changes live.
- Wrong or missing list lines fail closed (the page does not load).
