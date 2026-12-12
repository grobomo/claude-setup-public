# Plan: a browser Claude can use, with your logins (#187)

Ask (user, #187): a separate board for online browsing, where Claude can use sites with the user's logins. Agreed on #187: the user logs in through a web view on the phone; every purchase needs a yes for that exact item.

## Facts (checked 2026-12-11)
- Podman 6.1.4 is installed (`rpm -q podman`).
- Chromium 158 is in EPEL (`dnf list --available chromium chromium-headless`). Playwright is not packaged for EL10.
- Candidates seen on GitHub (not vetted yet): browserless, OpenBrowser, auto-browser.

## Design
1. One rootless Podman container, its own user, no host mounts except one profile volume.
2. Chromium (EPEL package inside the container) with the DevTools port bound to the container only. A small control script in this repo talks to it (no new framework, if the DevTools protocol is enough).
3. Login view: noVNC (or Chromium's own screencast) behind the VPN with a password, opened from the phone. Claude never sees typed passwords.
4. Log every action: URL, click, typed text (masked in password fields), download, one screenshot per page. Log in the private state dir, a daily summary on the board.
5. Rules, enforced by the control script, not only by prompts:
   - Pages on a deny list (checkout, payment, account settings) need a per-item yes comment before the click.
   - No downloads run; they are saved and listed.
6. Kill switch: `stop-browser.sh` stops the container and locks the profile.
7. Board: a new GitHub project "Browsing", one card per browsing task.

## Research (rule 7)
- Reddit (quarantined summaries; community opinion, weak):
  - r/selfhosted: nothing on topic.
  - r/Playwright: `storageState` keeps cookies and localStorage but not sessionStorage, so a persistent profile dir (`user-data-dir`) is more reliable for logins. Playwright MCP `--extension` attaches to a real Chrome profile (needs a desktop: not an option here). Stealth tools exist; we skip them on purpose.
- GitHub (on #187): browserless, OpenBrowser, auto-browser.

## Packages found (`dnf list --available`, 2026-12-11)
- chromium-headless 158 (EPEL), python3-websockets 14.2 (AppStream), novnc 1.5.0 (EPEL), weston 14 (EPEL, has a VNC backend).
- No Xvfb or TigerVNC server in EL10.

## Open choices
- Control: raw DevTools protocol (python3-websockets, distro) vs Playwright (pip) vs the browserless image.
- Login view: a small page that shows Chromium's own screencast (DevTools `Page.startScreencast`) and sends taps and typing back, vs weston VNC + noVNC.
- Leaning: DevTools + screencast. It uses only distro packages and two of them, has no display server, and one code path does both the logging and the blocking. Vetting is still needed before the decision record.

## Tests
- Container has no access to home files.
- A checkout URL is blocked without a yes; allowed with one.
- Password field text is masked in the log.
- Kill switch stops it within 10 s.
- Mutants: drop the deny check; log the raw password.

## Install
New packages and an image: vetting record first (rule 6), then ask on #187.

## Undo
`podman rm` the container and volume; remove the board.

## Progress
- 2026-12-12: the user said "ok, install". Built and running: `modules/browsing/` (container, control script, start/stop with lock). As built: [decision 0044](../decisions/0044-browser-container-built.md).
- Tests done: no home files visible (only /home/browser); checkout refused without a yes (exit 3), allowed with `--approved`; password masked (0 hits in the log); kill switch 0.3 s; both mutants caught; Chromium sandbox on (separate namespaces).
- Next: login view (screencast page over the VPN), check `--approved REF` against the GitHub comment, deny check on button text, log forwarding to the host, the "Browsing" board.
- 2026-12-12: `--approved REF` is now checked against GitHub (`check_approval` in control-browser.py). REF is the URL of the yes comment. It must be by the repo owner, start with "yes", follow an ask that contains the exact URL, and is used once (approvals-used file). Tests: 8 new checks; mutants (no owner check, ignore comment order) caught. Note: the account is shared (0010), so this guards mistakes, not a forged yes; asked the user on #187 (a: user presses Buy, b: second account, c: keep).
- 2026-12-12: deny check on button text: a click on a button whose text or aria-label says buy, pay, purchase, order, checkout, subscribe, confirm order/payment/purchase, or delete account is refused (exit 3) without an approved REF, even on a harmless URL. Tests: 33 ok; mutant (no text check) caught.
- 2026-12-12: interim until the #187 a|b|c answer: act() defaults to `refuse_until_decided`, so no --approved REF unlocks a deny URL or a buy/pay button yet. `check_approval` stays for when option c is picked. Tests: 35 ok; mutant (default back to check_approval) caught.
- 2026-12-12: the user answered "a" on #187: the user presses the final Buy button in the login view; Claude fills the cart and stops. `--approved` and `check_approval` removed; deny URLs and buy/pay buttons always refused. [Decision 0045](../decisions/0045-user-presses-buy.md). Tests: 25 ok; mutant (button check off) caught.
