# Plan: a browser Claude can use, with your logins (#187)
<!-- Index: Browser with your logins (#187) || built; login view next -->

Ask (user, #187): a separate board for online browsing, where Claude can use sites with the user's logins. Agreed on #187: the user logs in through a web view on the phone; every purchase needs a yes for that exact item.

## Facts (checked 2026-12-11)
- Podman 6.1.4 is installed (`rpm -q podman`).
- Chromium 158 is in EPEL (`dnf list --available chromium chromium-headless`). Playwright is not packaged for EL10.
- Candidates seen on GitHub (not vetted yet): browserless, OpenBrowser, auto-browser.

Status: building: "Browsing" board left (modules/browsing/README.md lists it as open). Log forwarding to the host built (#892). Container, control script, login view and kill switch built 2026-12-12/13 (decisions 0044, 0045).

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

## Step: login view input (2026-12-13, built; see "As built")
Goal: the user logs in to sites from the phone. The Browser page in the todo app is view only today; add taps and typing.
1. `control-browser.py` gets two actions for the app only: `tapxy FX FY` (fractions 0..1 of the frame; viewport size read from the page; `Input.dispatchMouseEvent` press + release) and `keys TEXT|--key NAME [--secret]` (`Input.insertText`; NAME one of Enter, Tab, Backspace via `Input.dispatchKeyEvent`). Values out of range or unknown NAME -> exit 2.
2. Log: actor "user", the VPN address the app saw, x/y in CSS px, label of the element at that point (`elementFromPoint`). Text is "***" when `--secret` is set or the focused element is a password field.
3. No deny check on these two (decision 0045: the user presses Buy). Claude's own actions keep it. Honest limit: Claude runs as the same Unix user and could call `tapxy` too; the rules guard against mistakes, not a compromised Claude (same limit as 0010). Every tapxy/keys line names the actor and the address, so a call from Claude (no address) stands out in the log.
4. comms-app: POST `/api/browser-tap` {fx, fy} and `/api/browser-keys` {text or key, secret}; same token and Origin checks as other posts. Runs the action with a 10 s timeout; one at a time (lock; busy -> 409). Browser off -> 409 "Browser off".
5. Page: tap on the frame -> tap; a text box with a "secret" tick (default on when the focused field is a password: not knowable from the frame, so the tick is manual and starts ticked), Send, and Enter/Tab/Back buttons. Buttons disabled while a request runs.
Tests: fractions -> px; out of range rejected; secret and password masked; actor and address logged; Claude's `click` still refused on a buy button; endpoints: token, Origin, bad values 400, busy 409, off 409, args passed right (fake command). Mutants: masking off; range check off; deny check removed from `click`. UI: screenshot on a phone-size viewport before asking the user.

### As built (2026-12-13)
Changed from the draft after the review by a fresh subagent:
- Own entry point `modules/browsing/input-browser.py`, not new `control-browser.py` actions: Claude's tool keeps its deny list untouched. One JSON request on stdin, never argv (typed text must not show in `ps`).
- Typed text is never logged, masked or not: only its length. The address must be a real remote one (loopback or empty -> refused, exit 3), so a call without the phone stands out.
- Stale guard: each tap carries the URL and frame time it was made on. App: frame more than 3 s newer, or no time -> 409 "The page changed. Look again". input-browser: page URL changed -> exit 4 (409).
- App rules for `/api/browser-*`: Origin required and equal to Host, JSON content type, one request at a time (busy 409), at most one per 200 ms (429), 10 s timeout (504; lock freed), browser off 409. Exit codes 2/3/4 -> 400/403/409, others 502.
- Page: the new frame is swapped in only once loaded, so a tap maps to what is on screen; text box is `type=password` with "Hide (password)" ticked by default; box cleared after Send.
Tests: `modules/browsing/tests/test_input_browser.sh` (mapping, address rule, stale, secret-leak check on log/stdout/stderr), comms-app BT1-BT9 (428 ok), mutants caught (origin, stale, length, off, rate, lock release, argv). CI screenshot run taps and types on `/live` with a fake input command (`21-live-input-187.png`).
Open: a click test against the real container (review item 12); runs only where the browser image is built.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Container, control script, start and stop with the kill switch (built: #187).
2. Deny list for URLs and buy/pay buttons; the user presses Buy, decision 0045 (built: #187).
3. Login view: taps and typing from the phone with `input-browser.py` (built: #187).
4. Copy the action log to the host, alarm on tamper (built: #892).
5. Click test against the real container: a test in `modules/browsing/tests/` that starts the image, clicks a harmless page and a deny button, and checks the log. It skips with one line where the image is not built. Mutant: deny check off. (built: #1118; the live path could not be run on the worker host, its Chromium does not start there: run it once where the image works)

Not in the list (needs the user): creating the "Browsing" board.
