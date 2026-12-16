# Dependencies: trusted third-party components

Everything we did not write. One row per component. A component is added only after a review
(global rule 6). Hashes let anyone confirm they have the same bytes we reviewed.

## Update policy

- **Cooldown:** do not adopt a release younger than 7 days (compromised releases are usually
  caught within days). Exception: an urgent security fix, reviewed first.
- **Pin exactly:** version + checksum, or a full commit SHA. Never a moving tag or "latest".
- **Check for known vulnerabilities monthly** (and before any update), see below.

## Components

| Component | Version / pin | Source | Verified by | Hash (sha256 unless noted) | Used by | Review |
|---|---|---|---|---|---|---|
| gh (GitHub CLI) | 2.106.0 | github.com/cli/cli release | checksum file + `gh attestation verify` (built by cli/cli release workflow) | tarball `a476449fa9625413c54a3734eded62e9e480e49f421ff08e7f3b3879c059a033`; binary `8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb` | `~/.local/bin/gh` | [0010](../decisions/0010-github-account.md) |
| Claude Code | 2.1.337 | official installer (claude.ai/install.sh) | **verified** 2026-12-07: GPG-signed manifest (key fingerprint matches docs) + SHA256 match (modules/claude/install/verify-claude-code-install.sh) | binary `e102f5752019657477a0f39f9c8eed2bab7bf99e6adbbe4be10f939a8990e282` | everything | todo: review installer for setup script |
| reddit-reader | commit `271feefdbe127b4f90fcd6e4114210c1b1e7d4d0` | github.com/aebrer/reddit-reader | full code read | source zip `5e19226b1b549c4230a79c622482b03482db50ccebb62571cf0a550ce67f9ec9` | `tools/reddit` | [0007](../decisions/0007-review-reddit-reader.md) |
| curl_cffi | 0.17.0 | PyPI | hash matches PyPI; popular, active | in `~/projects/reddit-reader/requirements.lock` | reddit-reader | [0007](../decisions/0007-review-reddit-reader.md) |
| cffi | 2.1.1 | PyPI | hash matches PyPI | in `requirements.lock` | curl_cffi | [0007](../decisions/0007-review-reddit-reader.md) |
| certifi | 2026.11.20 | PyPI | hash matches PyPI | in `requirements.lock` | curl_cffi | [0007](../decisions/0007-review-reddit-reader.md) |
| pycparser | 3.12 | PyPI | hash matches PyPI | in `requirements.lock` | cffi | [0007](../decisions/0007-review-reddit-reader.md) |
| actions/checkout | v7.0.1 = commit `3d3c42e5aac5ba805825da76410c181273ba90b1` | github.com/actions/checkout | official GitHub action; pinned by commit | (commit SHA) | ssh-key-login-setup CI | this page |
| playwright (Python) | 1.65.3 | PyPI (Microsoft) | `pip --require-hashes` in CI | wheel manylinux1_x86_64 `e1615b0858acfc20ca2b81bfdb74a0792a5e614889f296300d222446a55a77bf` | comms-app screenshots CI; tools/snap-live-app on the server (#647, needs Chrome); worker pre-push check (`tools/check-comms-app-browser`, #670, same pins in `modules/comms-app/tests/playwright-req.txt`) | [0034](../decisions/0034-playwright-screenshots-in-ci.md) |
| greenlet | 3.5.6 | PyPI | `pip --require-hashes` in CI | wheel cp312 manylinux x86_64 `975736b002ed080d124cf81a79cb7e05cb26d6b3f5c7a7b651c0fcce70353aa1` | playwright | [0034](../decisions/0034-playwright-screenshots-in-ci.md) |
| actions/upload-artifact | v7.0.2 = commit `cf430e030ddbb5b0abf93d22962f4752f3646cd9` | github.com/actions/upload-artifact | official GitHub action (actions org); pinned by commit | (commit SHA) | comms-app screenshots CI | [0034](../decisions/0034-playwright-screenshots-in-ci.md) |
| actions/upload-pages-artifact | v5.0.0 = commit `fc324d3547104276b827a68afc52ff2a11cc49c9` | github.com/actions/upload-pages-artifact | official GitHub action (actions org); action.yml read 2026-12-08: tar + actions/upload-artifact pinned by commit; pinned by commit | (commit SHA) | publish-wiki-pages CI (#69) | this page |
| actions/deploy-pages | v5.0.1 = commit `368f82528645a54fb793d4d04e342629a3f51346` | github.com/actions/deploy-pages | official GitHub action (actions org), node24; needs pages:write + id-token:write (deploy job only); pinned by commit | (commit SHA) | publish-wiki-pages CI (#69) | this page |
| earlyoom | 1.9.0 (rpm `1.9.0-1.el10_2.alma_altarch`), not yet installed | EPEL 10 (AlmaLinux build) | rpm signature RSA/SHA256 key `b620c02335d447a6` (`rpm -qp`) | rpm `7da9913d678712051748c05145e21340ae12b89f1a5927ffb782597d46d52408` | `modules/system/maintenance/setup-earlyoom.sh` | [0074](../decisions/0074-review-earlyoom.md) |
| gitleaks | 8.30.1 (release binary, CI and local daily scan; not the Action) | github.com/gitleaks/gitleaks release | sha256 in release checksums file = sha256 of download (2026-12-07); checked again in CI before running | tarball linux_x64 `551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb` | claude-setup CI scan-private-data.yml; reusable scan-for-leaks.yml; local `modules/monitoring/leak-scan` (binary at `~/.local/lib/claude-setup/gitleaks`, installer checks the sha256, #205) | [0021](../decisions/0021-gitleaks-in-ci.md); update: check security releases monthly |
| CI container images (ssh-key-login-setup) | `alpine:latest`, `debian:stable`, `fedora:latest`, `almalinux:10` | Docker Hub official images | **not pinned** (tags move) | - | ssh-key-login-setup CI (test only, never shipped) | todo: pin by digest; move off Docker Hub like [0089](../decisions/0089-ci-images-off-docker-hub.md) |
| CI container images (claude-setup) | `quay.io/almalinuxorg/almalinux:10`, `:10.2` (deliberately behind); `public.ecr.aws/docker/library/debian:12`, `.../alpine:3.20` | quay.io `almalinuxorg` (the AlmaLinux project); ECR Public `docker/library` (Docker Official Images, published by Docker) | **not pinned** (tags move: current security fixes; 10.2 must stay an older point release) | - | `.github/workflows` (test only, never shipped); guard `tools/check-workflow-images` | [0089](../decisions/0089-ci-images-off-docker-hub.md); todo: pin by digest |
| almalinux/10-init (CI image) | 10.3 (tag latest, 2026-11-16) | quay.io `almalinuxorg/10-init` (same digest as Docker Hub `almalinux/10-init`, [0089](../decisions/0089-ci-images-off-docker-hub.md)); the `almalinux` org (the AlmaLinux project; same publisher as the official image) | official publisher; used only on throwaway CI runners, privileged (systemd), never shipped | digest `sha256:23e971919940bec58a6bd560691f1368ce103ecfb4776386acd5af0c3ad2a549` (index) | vps-builder log-forwarding e2e test (#68) | pinned by digest; bump by hand |
| epel-release-almalinux-altarch | 10-9.el10.alma_altarch | AlmaLinux extras repo | signed by AlmaLinux key c2a1e572 (already trusted); scripts read (one echo); adds key `RPM-GPG-KEY-AlmaLinux-10-EPEL-AltArch` fp 68DD137B7690F4735197C4B1B620C02335D447A6 (same bytes as repo.almalinux.org copy) | rpm `c9e68803176e66a552d857b3d950e381d2d36d2920a49d446b8a65ab269264cf` | ShellCheck | [0018](../decisions/0018-epel-almalinux-altarch.md); status: vetted, install pending |
| ShellCheck | 0.10.0-3.el10_0.alma_altarch | AlmaLinux EPEL rebuild, pinned to `10.2` branch | signed by EPEL AltArch key 35d447a6; no scripts; deps libc/gmp/libffi (base) | rpm `a06720fa78eeb7c52b88ce2e850f9ae08a8018b471a1a9978d30391fbb8f1b6e` | local lint before push (`tools/ship`) | [0018](../decisions/0018-epel-almalinux-altarch.md); status: vetted, install pending |
| shellcheck (CI) | 0.10.0 release binary, same version as the server's EPEL package | github.com/koalaman/shellcheck release v0.10.0 | no upstream checksum for this release: sha256 computed on download 2026-12-14 (trust on first use); checked in CI before unpacking | tarball linux.x86_64.tar.xz `6c881ab0698e4e6ea235245f22832860544f17ba386442fe7e9d629f8cbedf87` | CI jobs that run shellcheck, via `tools/install-shellcheck` | [0058](../decisions/0058-one-shellcheck-version.md); update: together with the EPEL package (ship --plan WARNs on drift) |
| gnupg2, git-core | distro (2.4.5 / 2.52.1) | AlmaLinux BaseOS / AppStream | distro trust (gpgcheck) | rpm database | key checks; git workflow | distro; install pending |
| ansible-core (+ python3-jinja2, -pyyaml, -resolvelib, -cryptography, -packaging; git-core) | 2.16.19-2.el10 (control node); target needs only python3 | AlmaLinux AppStream | distro trust (gpgcheck); Red Hat still ships errata for 2.16 in RHEL 10 (RHBA-2026:18368, RHSA-2026:13508); upstream 2.16 is older, exact AppStream end date unconfirmed | rpm database | modules/vps-builder (planned) | [0029](../decisions/0029-ansible-for-vps-builder.md); installed 2026-12-08 02:01 |
| rhel-system-roles | 2.4.2-0.1.el10 (control node) | AlmaLinux AppStream (Red Hat's supported Ansible roles: sshd, firewall, selinux, journald, auditd, sudo, timesync, logging, aide, ...) | distro trust (gpgcheck); needs ansible-core | rpm database | modules/vps-builder (planned) | [0029](../decisions/0029-ansible-for-vps-builder.md); installed 2026-12-08 02:01 |
| dnsmasq | 2.90-8.el10_3.1 | AlmaLinux AppStream | `rpm -K` signatures OK; RPM changelog CVE fixes read | rpm database | VPN name claude.internal (modules/network/wireguard) | [0035](../decisions/0035-dnsmasq-vpn-name.md) |
| openssl | 3.5.10 (distro) | AlmaLinux BaseOS | distro trust (gpgcheck) | rpm database | private CA scripts (modules/network/private-ca); tested in local podman image `localhost/claude-openssl-test` until the host install (gsu run, plan step 1) | distro; host install pending (#183) |
| podman, coreutils (df, du) | distro (podman 6.1.4, coreutils 9.5; already installed, nothing new) | AlmaLinux AppStream / BaseOS | distro trust (gpgcheck) | rpm database | disk monitor and cleanup timers (modules/monitoring/disk-monitor, #720): `df -P`, `du -xk -d 2`, `podman image prune -f` | distro; updates with dnf |
| AlmaLinux packages | as installed | AlmaLinux repos | GPG-signed (`gpgcheck=1` in `/etc/dnf/dnf.conf`) | rpm database | the server | distro trust |
| openscap-scanner + scap-security-guide | distro, as installed (1.4.6-1.el10_3.alma.1 0.1.82-2.el10_2.alma.4) | AlmaLinux 10 AppStream | dnf GPG-signed packages | distro (rpm -V) | CIS scan here; role vps_cis_baseline on VPSes (oscap --remediate, SSG's own fixes) | 2026-12-08: official AlmaLinux packages (rule 6: distro repo); no third-party collections needed |
| claude-code (rpm) | 2.1.332 (builder server + vps2) | Anthropic dnf repo downloads.claude.ai/claude-code/rpm/stable | dnf gpgcheck=1; key fingerprint 31DDDE24...1A7ECACE pinned (rpm_key fingerprint; wrong one fails on fresh import, tested 2026-12-08) | repo signature | Claude Code (#40 here, role vps_claude_code on VPSes) | 2026-12-08: vendor's own signed repo (rule 6); same key as the verified native installer |
| AlmaLinux base image | 10.3, pinned by digest | docker.io/library/almalinux | digest pin (content-addressed) | `ccf217024b3d5e268cc208d1edb384a1edee6359370cf6ea1ecbc42254e57375` (manifest) | `modules/browsing/Containerfile`, `modules/video-frames/Containerfile` | [0044](../decisions/0044-browser-container-built.md) |
| RPM Fusion free: ffmpeg (inside the video-frames image only) | ffmpeg 7.1.6-1.el10; rpmfusion-free-release-10-1 | download1.rpmfusion.org (RPM Fusion, documented by the AlmaLinux wiki) | key fingerprint `5FC4AE73FC2B08B9DFE7EB990C8489D8DB85DDD7` checked in 3 places and enforced at build (fail-closed); dnf gpgcheck on every package | key fingerprint (packages float: rebuilt with `--no-cache`) | `modules/video-frames/` (rootless podman, no network) | [0047](../decisions/0047-video-frames-container.md); update: rebuild weekly + on ffmpeg advisories |
| chromium-headless | 159.0.8154.58-1.el10_3 | EPEL 10 (Fedora, x86_64) | RPM GPG signature, key E37ED158 (dnf gpgcheck=1) | RPM signature (dnf) | browser image (`localhost/claude-browser`) | [0043](../decisions/0043-browser-packages.md), [0044](../decisions/0044-browser-container-built.md) (cooldown exception: 273 CVEs fixed) |
| python3-websockets | 14.2-2.el10_0 | AlmaLinux AppStream | RPM GPG signature (dnf) | RPM signature (dnf) | browser image | [0043](../decisions/0043-browser-packages.md) |

## How to check for known vulnerabilities

- **Distro packages:** `dnf updateinfo list --security` (171 updates pending on 2026-12-05;
  applied by the setup script's first step).
- **Python packages and Go tools:** query OSV (https://osv.dev), no install needed:
  `curl -X POST https://api.osv.dev/v1/query -d '{"package":{"name":"cffi","ecosystem":"PyPI"},"version":"2.1.1"}'`
- **GitHub repos:** Dependabot vulnerability alerts (enabled on ssh-key-login-setup).

## Check log

| Date | Scope | Result |
|---|---|---|
| 2026-12-06 | OSV: curl-cffi 0.17.0, cffi 2.1.1, certifi 2026.11.20, pycparser 3.12, gh 2.106.0 | 0 known vulnerabilities |
