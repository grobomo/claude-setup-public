# Plan: browse the wiki like Wikipedia, from the phone (#69)
<!-- Index: Wiki viewer: browse the wiki like Wikipedia from the phone || draft, #69 -->

Status: building: topic pages, nightly wiki review and the private site copy left. Built: renderer (`modules/wiki-viewer/`, 2026-12-08), option C GitHub Pages (`publish-wiki-pages.yml`), noindex, option A WireGuard (see vpn-address-and-name.md).
Card: claude-comms#69. Module: modules/wiki-viewer.

## Goal (user, #69)
"view the wikis in this project like I would browse Wikipedia ...
serve the pages in the style of Wikipedia and then open a tunnel so I
can view the web pages in my phone browser ... I'd prefer a simple
ssh tunnel ... keep our system simple and self reliant".

## Two parts
1. **Renderer** (needed in every option): turn wiki/*.md into HTML
   pages that look like Wikipedia: title, left sidebar (index from
   wiki/README.md), page contents box, working links between pages,
   simple search. Built from `python3-markdown` 3.5.1 (AlmaLinux
   BaseOS: distro) + our own CSS + Python stdlib. Static files: no
   server code to attack; regenerated when the wiki changes.
2. **Delivery** to the phone: the open question below.

## Facts found (2026-12-08)
- iOS suspends apps in the background: Termius's docs say SSH sessions
  AND port forwarding stop within ~20-30 s, and location tracking does
  not help (docs.termius.com FAQ "keep Termius sessions alive in the
  background"). So a tunnel app + Safari on the same iPhone is
  unreliable. iSH has a battery-costly trick (`cat /dev/location`, iSH
  wiki "Running in background"; 2020 blog note), not proven for tunnels.
- A VPN app is different: iOS keeps VPNs running in the background.
- Existing generators (MarkPub, makesite.py, Hastie) are third-party
  and not Wikipedia-styled; our renderer is ~150 lines on distro parts.

## Delivery options
- A. **WireGuard** (my pick): VPN, self-hosted on this server (kernel
  module + `wireguard-tools`, distro), official WireGuard iPhone app.
  Works in the background; the web server listens only on the VPN
  address. Cost: one UDP port open (WireGuard answers nothing without
  a valid key); one new phone app (vet first, rule 6).
- B. **SSH tunnel** (iSH `ssh -L` + the location trick): no new app,
  but fragile and drains battery; may stop when Safari is in front.
- C. **GitHub Pages**: the wiki is already public; publish the HTML
  there. No server exposure, works anywhere, but depends on GitHub.
- (Tailscale: easiest VPN, but a third-party service; user prefers not.)

## Steps
1. Renderer + tests (links, sidebar, every page renders, no network).
2. Delivery per the user's choice (vet the software first).
3. Rebuild on every wiki change (tools/ship hook or a timer).

## Phases (each one worker-ok card, in this order)

1. Renderer and tests (built: #69).
2. Option C, GitHub Pages workflow, noindex (built: #69).
3. Topic pages (built: #1255): a map file (`wiki/topics.map`), `tools/build-wiki-topics.py` builds `wiki/topics/TOPIC.md`, and `--check` fails when a lesson or decision has no topic. Records stay unchanged.
4. Nightly wiki review: a script that lists pages changed that day (all pages weekly) and checks facts, clarity and secrets, for a role agent to run (built: #1288): `tools/list-wiki-review-pages.py` lists them plus a checklist and mechanical SECRET hits; the role agent and timer are not installed.

Not in this list (deploy, the user or a decision): the private copy of the site over WireGuard or an SSH tunnel, moving pages about open gaps to the private repo, and the timer install.

## Decided 2026-12-08 (user, #69): try all three
Order: C (GitHub Pages, no server change), then B (iSH tunnel: the
user tests on the phone), then A (WireGuard: vet the app first).
- C: workflow .github/workflows/publish-wiki-pages.yml (public repo
  only; renders in AlmaLinux 10; official actions pinned by commit).
  LIVE 2026-12-08 04:00 CST: https://OWNER.github.io/REPO/ (real link on the #69 card)
  (rebuilt on every push that touches wiki/).

## Next (user, #69, 2026-12-08), after the usage reset
- Nightly wiki review: pages changed that day, daily; all pages weekly.
  Check facts, clarity, secrets.
- Topic pages: a map file (lesson/decision number -> topics), a script
  builds wiki/topics/<topic>.md (decisions, lessons, patterns); CI fails
  if a new lesson or decision has no topic. Records stay unchanged.
- Public-wiki risk: DECIDED b+c (user, #69, 2026-12-08). b done: noindex on
  every page. c to build: pages about open gaps / our defenses move to
  the private repo; a private copy of the site, reached over WireGuard or
  an SSH tunnel (options A/B above). User: "no IPs leaked now but one day
  there might be".
