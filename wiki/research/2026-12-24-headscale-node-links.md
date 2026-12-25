# Research: headscale for links between nodes (#2844)
<!-- Index: Headscale for node links (#2844) || vetting, vs WireGuard and ssh, recommendation -->
Topics: security deploy-and-services

Checked 2026-12-24. Part of #1728 (pod watch). Question: should the pod nodes link through headscale (a self-hosted Tailscale control server)? Nothing was installed. Repo files and API counts below were read with `gh api` on 2026-12-24; each links to its source.

## Short answer
Not now. Headscale solves "nodes behind NAT cannot reach each other". Our watch group does not have that problem: every link is a plain ssh to a reachable address, and a watcher must not depend on a new shared server (#2798 lists the failure rule). Revisit only if a node ends up behind NAT with no public address. Details and the recommendation are at the end.

## What it is
- Headscale re-implements the Tailscale control server for one network ("a _single_ Tailscale network (tailnet)"), aimed at "self-hosters and hobbyists" (https://github.com/juanfont/headscale/blob/main/docs/about/faq.md).
- It is only the control server (keys, addresses, policy, who may talk to whom). Traffic is WireGuard between the nodes, relayed through a DERP server when no direct path exists (https://github.com/juanfont/headscale/blob/main/docs/ref/derp.md).
- Needs a public IP, HTTPS on tcp/443, a dedicated user, and optionally udp/3478 for STUN (https://github.com/juanfont/headscale/blob/main/docs/setup/requirements.md).

## Vetting of headscale (global rule 6)
Source:
- Not in AlmaLinux or EPEL as far as the project says.
- Official artifacts: static binaries and DEB (Debian/Ubuntu only).
- RPM only via a third-party COPR (https://github.com/juanfont/headscale/blob/main/docs/setup/install/community.md).
- Containers are "not officially supported" (same page).

Maintainers:
- Top committers: kradalby 3556, juanfont 1011, nblock 194 (https://api.github.com/repos/juanfont/headscale/contributors).
- Both maintainers "have full-time jobs" (https://github.com/juanfont/headscale/blob/main/docs/about/faq.md).
- One active maintainer is employed by Tailscale, reviewed by the others (https://github.com/juanfont/headscale/blob/main/README.md). So the project is partly tied to the company it replaces.

Age, activity:
- Created 2020-06-21, last push 2026-12-24, 47k stars, not archived (https://api.github.com/repos/juanfont/headscale).
- 0.29.9 and 0.30.0 pre-releases in the week before this check (https://api.github.com/repos/juanfont/headscale/releases).

License:
- BSD-3-Clause (https://github.com/juanfont/headscale/blob/main/LICENSE).

Signed releases:
- Checksums only: goreleaser has a `checksum:` section (https://github.com/juanfont/headscale/blob/main/.goreleaser.yml).
- Release assets include `checksums.txt`; no `.sig`, `.asc` or cosign files (https://api.github.com/repos/juanfont/headscale/releases).
- A checksum fetched from the same place as the file does not prove who built it.

Security policy:
- No SECURITY.md in the repo (https://api.github.com/repos/juanfont/headscale/contents/SECURITY.md answers 404).
- No org-level `.github` repo (https://api.github.com/repos/juanfont/.github answers 404).
- No published GitHub security advisories (https://api.github.com/repos/juanfont/headscale/security-advisories returns `[]`).
- So there is no stated private reporting route.

Advisories, CVEs:
- Headscale-own: CVE-2023-47390, bearer tokens in info logs (https://osv.dev/vulnerability/CVE-2023-47390).
- Go-library CVEs fixed by Fedora's update to 0.28.0 (https://www.tenable.com/plugins/nessus/303915).
- 2026-10 "Tailworm": an uncoordinated 11-finding audit by Cyberdione Labs of Tailscale client 1.104.2 and headscale 0.29.5 (https://dailysecurityreview.com/resources/researcher-publishes-11-unpatched-tailscale-and-headscale-flaws/).
- Headscale 0.29.7 (2026-10-30) "is a security release ... None are critical, but some can cause denial of service in Headscale" (https://github.com/juanfont/headscale/releases/tag/v0.29.7, https://github.com/juanfont/headscale/blob/main/CHANGELOG.md).
- No per-finding map found, so full coverage is unconfirmed.
- Related: the third-party web UI Headplane had CVE-2026-46484, path traversal (https://nvd.nist.gov/vuln/detail/CVE-2026-46484). A UI is optional and not needed here.

Audits:
- No independent audit found.
- The 0.29.7 notes mention scans by "Anthropic's oss-scanner project": an automated scan, not an audit (https://github.com/juanfont/headscale/releases/tag/v0.29.7).
- Tailworm was a third-party audit, unrequested.

Dependencies:
- Go module with `go.mod` and `go.sum`; it pins `tailscale.com` (https://github.com/juanfont/headscale/blob/main/go.mod).
- Issue 3602 reported the pin was behind a Tailworm fix; closed (juanfont/headscale#3602).
- Look-alike risk: low (juanfont is the long-standing owner).

Stability:
- Upgrades must go one minor version at a time (https://github.com/juanfont/headscale/blob/main/docs/about/faq.md).
- "performance is not part of the consideration" (same page).
- Pre-1.0 (0.x).

Permissions:
- Holds every node's identity and the access policy.
- Runs as its own user, public HTTPS.
- Compromise lets an attacker add a node to the network and read its policy.

## Does each node need the Tailscale client?
Yes. Headscale is only the server; nodes run the stock Tailscale client `tailscaled` ("make Headscale available to Tailscale clients", https://github.com/juanfont/headscale/blob/main/docs/setup/requirements.md; the 0.29.7 notes name a minimum client, v1.80.0, https://github.com/juanfont/headscale/releases/tag/v0.29.7). Vetting the client:
- Source: Tailscale's own signed rpm repo exists for el9 and el10 (`gpgcheck=1`, `repo_gpgcheck=1`, https://pkgs.tailscale.com/stable/centos/9/tailscale.repo; the el10 path answers HTTP 200). Not in the AlmaLinux base repos (not checked beyond that; confirm with `dnf info tailscale` before any install).
- Company and code: Tailscale Inc.; repo created 2020-01-31, pushed 2026-12-23, BSD-3-Clause (https://api.github.com/repos/tailscale/tailscale).
- SECURITY.md with a private report address (https://github.com/tailscale/tailscale/blob/main/SECURITY.md); many published advisories (https://api.github.com/repos/tailscale/tailscale/security-advisories).
- Main authors bradfitz 3677, danderson 885 (https://api.github.com/repos/tailscale/tailscale/contributors).
- Tailworm hit the client too (SSH forwarding, root escalation); fixed in 1.104.4 (https://github.com/juanfont/headscale/releases/tag/v0.29.7; https://thehackernews.com/2026/10/tailscale-patches-ssh-flaws-that-could.html). The client fix must be applied on every node, headscale alone does not do it.
- What stays Tailscale's: the client code, its release channel and its security bulletins. What leaves: the coordination server (headscale replaces it), account and sign-in. Not verified here: whether the client still contacts Tailscale-run logging or relay servers by default. That needs a test node (read the client docs and watch its traffic) before any rollout. Do not assume it is zero.
- Use only the connection part: leave Tailscale SSH, Serve and Taildrive off. Tailscale SSH is the part that Tailworm hit; plain sshd needs none of it.

## Comparison for the watch group
Today: each node sends a beat over plain ssh with a forced command to every peer, and checks theirs (modules/deadman/pod-beat, wiki/howto/set-up-watch-group.md). No shared server; one key per sender.

Three options:
- A = ssh links (today)
- B = plain WireGuard (distro)
- C = headscale + Tailscale client

Direct pings:
- A: yes, over the public address.
- B: yes, over a private mesh.
- C: yes, private mesh, NAT traversal.

Repair access:
- A: ssh on a public port.
- B: ssh over the tunnel; sshd can close to the world.
- C: same as B, plus policy rules.

Behind NAT:
- A: needs a reachable address.
- B: needs one public hub or UDP forwarding.
- C: works (DERP relay as fallback).

Adding a node:
- A: one key line per peer (already scripted).
- B: edit every peer's config (full mesh).
- C: one login or auth key.

New choke point:
- A: none.
- B: none shared (each tunnel stands alone).
- C: the control server.

Parts to patch:
- A: sshd.
- B: kernel `wireguard` (in the RHEL 10 / AlmaLinux 10 kernel; check with `modinfo wireguard`) and `wg` tools.
- C: headscale, the Tailscale client on every node, TLS cert, database.

Alerts if it fails:
- A, B: beat gap.
- C: beat gap, but the beat path also depends on the control server for new keys and route changes.

New choke point, written in the format of #2798: part = the headscale server; fails = host down, certificate expired, database lost, upgrade skipped; the pod sees = existing links keep working for a while (the client holds the last network map) but a new or re-keyed node cannot join, and policy changes stop; owner = manager. Not proven here: how long a node keeps working with the server down. Test it on a throwaway pair before relying on it.

A watcher exists to say "that node is down". Putting it on a path that needs one extra shared server, which is itself a node to watch, adds the very failure we are trying to see.

## Community opinion (not official docs)
- Community opinion (Reddit, not docs), from the manager's research notes on #1728:
  - Headscale is light and stable; its default systemd unit is tightly sandboxed and runs as an unprivileged user. The poster had used it for only a few weeks (https://reddit.com/r/selfhosted/comments/13et1uu/has_anyone_used_headscale/).
  - Two users run it on a VPS behind Caddy with Authentik as the OIDC login, so the web page sits behind SSO; one had no answer on whether a stolen client machine is a risk; from these threads (https://reddit.com/r/selfhosted/comments/13et1uu/has_anyone_used_headscale/, https://reddit.com/r/selfhosted/comments/133l66a/headscale_security/, https://reddit.com/r/selfhosted/comments/1xgr3b3/first_homelab_wireguard_vs_headscalenetbird_plus/).
  - The UDP side only answers peers that hold a valid node key, like plain WireGuard (https://reddit.com/r/selfhosted/comments/133l66a/headscale_security/).
  - Plain WireGuard is safe to expose because it ignores unauthenticated traffic; from these threads (https://reddit.com/r/selfhosted/comments/13et1uu/has_anyone_used_headscale/, https://reddit.com/r/selfhosted/comments/133l66a/headscale_security/, https://reddit.com/r/selfhosted/comments/1xgr3b3/first_homelab_wireguard_vs_headscalenetbird_plus/).
  - Headscale does not reduce exposure: it swaps UDP 51820 for TCP 443 (plus UDP 3478 if STUN is self-hosted). Its gain is manageability: central ACLs, no hand-edited peer configs (https://reddit.com/r/selfhosted/comments/1xgr3b3/first_homelab_wireguard_vs_headscalenetbird_plus/).
  - The Tailscale SSH vulnerability matters only if untrusted users are in the tailnet; keep node approval on; from these threads (https://reddit.com/r/selfhosted/comments/13et1uu/has_anyone_used_headscale/, https://reddit.com/r/selfhosted/comments/133l66a/headscale_security/, https://reddit.com/r/selfhosted/comments/1xgr3b3/first_homelab_wireguard_vs_headscalenetbird_plus/).
  - Forcing all clients through one exit node is trickier on Headscale than on NetBird; from these threads (https://reddit.com/r/selfhosted/comments/13et1uu/has_anyone_used_headscale/, https://reddit.com/r/selfhosted/comments/133l66a/headscale_security/, https://reddit.com/r/selfhosted/comments/1xgr3b3/first_homelab_wireguard_vs_headscalenetbird_plus/).
  Summary: Reddit agrees with the docs: the gain is management of many nodes, not less exposure.
- Stack Exchange: the API search for headscale on Server Fault, Unix and Security found no headscale question at all; the one related hit is a low-score question about running WireGuard beside Tailscale (https://serverfault.com/questions/1122888). No evidence either way.
- Other places (weaker than Reddit and Stack Exchange per the rules; Hacker News is marked weak):
  - A guide says plain WireGuard is fine with stable public addresses; with many machines behind NAT you want a control plane (https://dev.to/selfhostingsh/tailscale-vs-wireguard-which-vpn-should-you-use-3nij).
  - Headscale is "right for a specific need": regulation, privacy, more than 100 devices, own identity provider (https://dev.to/selfhostingsh/headscale-vs-tailscale-self-hosted-control-plane-1h1f). Our case matches none.
  - Lemmy self-hosters: both are "awesome", pick headscale "because I can" (https://lemmy.nekusoul.de/post/52489). Mostly hobbyist use, mixed to positive.
  - Privacy Guides forum thread on the choice (https://discuss.privacyguides.net/t/tailscale-vs-headscale/22413).
  Summary: community advice matches the docs: headscale is for hobby and lab setups with NAT, not for a few reachable servers.

## Existing projects
Headscale is the existing project. I found no smaller alternative worth vetting: netbird and nebula were not looked at in this card (out of scope; name them if the NAT case ever comes up).

## Recommendation
1. Do not adopt headscale for the watch group now. It adds a shared control server (a new choke point for a watcher), a second thing to patch on every node (the Tailscale client, with a recent root-escalation class bug), checksums without signatures, no security policy, and pre-1.0 upgrade rules. It gives no gain: our nodes are reachable.
2. If a private link or closed ssh port is wanted later, use plain WireGuard from the distro: no new server, nothing shared. Check with `modinfo wireguard` and the AlmaLinux and RHEL 10 docs first.
3. If a node ever sits behind NAT with no public address, reopen this card. Then run a throwaway test first: two nodes, headscale on a free port, measure how long links live with the server stopped, and what the client contacts at Tailscale. Vet the COPR or build from a pinned tag then (rule 6 again).
4. Cheaper first step for repair access: ssh keys with forced commands and a firewall allow-list per peer, which are already in the pod-watch setup.

## Open
- Client behaviour when headscale is down: not tested.
- Whether the client contacts Tailscale-run servers by default with headscale: not tested.
- Tailworm: no per-finding fix map.
- Reddit: done, see Community opinion (#2862).
