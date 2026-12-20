# 0047: Video frames: RPM Fusion ffmpeg in a container (#229)
<!-- Index: 0047: Video frames: RPM Fusion ffmpeg in a container (#229) || accepted -->

Status: accepted 2026-12-12 (the user chose "a" on #229: RPM Fusion ffmpeg). How it is installed (container, not host) is my choice, under the "decide, document, proceed" rule.

## Context
Phone videos attached to issues should become frames I can look at: 1 frame per second, then only frames where the picture changed plus 1 every 10 s.
- iPhone video is HEVC or H.264. EPEL's `ffmpeg-free` has neither decoder, so it cannot read them (tested in an almalinux:10 container).
- RPM Fusion free ships ffmpeg 7.1.6 with both decoders (tested: decode, libx265 encode, 1 fps extraction). In a bare container it pulls 301 packages (180 MB download, 645 MB installed).
- ffmpeg parses the untrusted file. Its decoders get code-execution CVEs often, e.g. CVE-2026-66036 (crafted video, vf_hqdn3d), listed in Fedora 45 advisories ([linuxsecurity.com](https://linuxsecurity.com/advisories/fedora/fedora-45-ffmpeg-2026-91259c13b9)).

## Options
1. Install EPEL + RPM Fusion on the server (gsu run). Adds a third-party repo to the host, and its 301 packages update with every `dnf upgrade`. A bad video runs code as my user, with my network and files.
2. Same packages inside a rootless podman image. Nothing new on the host, no gsu. Each run is `--network=none`, `--cap-drop=all`, read-only, with only the one video and an output folder mounted.
3. Frames made on the phone (canvas). Ruled out on #229: WebKit bug 236604 makes canvas frame grabs on iPhone unreliable.

## Choice
Option 2. Code: `modules/video-frames/`.

## Vetting (rule 6)
- Source: RPM Fusion, a long-running community repo that AlmaLinux's own wiki documents for codecs ("epel-and-rpmfusion" page). Release package `rpmfusion-free-release-10-1`, built 2025-03-04.
- Signature: the release RPM is signed with key ID DB85DDD7. Fingerprint `5FC4 AE73 FC2B 08B9 DFE7 EB99 0C84 89D8 DB85 DDD7`, matched in 3 places: the key file inside the release RPM, the key file on download1.rpmfusion.org (HTTPS), and https://rpmfusion.org/keys. dnf keeps `gpgcheck=1` for every package.
- Base image: `almalinux:10` pinned by digest (same as decision 0044).
- Input hardening: `-protocol_whitelist file` stops a crafted file (playlist, concat) from making ffmpeg open other files or URLs. The network is off anyway.
- Community (rule 7): Reddit searches (r/ffmpeg, r/AlmaLinux, through the quarantine) had nothing on sandboxing ffmpeg. One r/AlmaLinux post used EPEL + RPM Fusion per the AlmaLinux wiki for video codecs. A "github" search found frame extractors using the same `select=gt(scene,...)` filter (e.g. the claude-video repo), but nothing worth taking on as a dependency for a 20-line script.

## Why
Option 2 gets the codecs the user chose and keeps the riskiest parser away from my files, my network and the host's package set. A compromise lands in a throwaway container that sees only the video. The cost is disk (about 0.8 GB image; 22 GB free) and a rebuild to update.

## Update policy
Rebuild the image weekly (and on any ffmpeg advisory), so `dnf` inside gets current RPM Fusion and AlmaLinux fixes. Tracked in wiki/inventory/dependencies.md.
