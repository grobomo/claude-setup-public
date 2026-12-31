# Browsing: a sandboxed browser Claude can drive (#187)

A headless Chromium in a rootless Podman container. Claude drives it over the DevTools protocol with `control-browser.py`, which runs inside the container (Chromium only listens on the container's loopback, so the host has no open port). Plan: [wiki/plans/online-browsing.md](../../wiki/plans/online-browsing.md). Packages: [decision 0043](../../wiki/decisions/0043-browser-packages.md).

## Parts
- `Containerfile`: the image (Chromium plus the scripts).
- `start-browser.sh`: starts the container.
- `stop-browser.sh`: the kill switch.
- `control-browser.py`: Claude's commands.
- `input-browser.py`: taps and keys from the login view.
- `forward-browser-log.sh`: copies the log to the host.
- `install-forward-browser-log.sh`: removes the old minute timer (the clock runs the copy now).
- `allow-lists/`: the URL allow list per role (#4437).
- `gsu-browser-egress-steps.md`: root steps for the proxy and firewall rule (#4437).
- `README.md`: this page.
- `tests/`: the tests, all with fakes except one real-container click test.

## Safety
- Container: its own user, no host mounts (two named volumes: profile, log), `--cap-drop=all` plus `SYS_CHROOT` (needed for Chromium's own sandbox), `no-new-privileges`, 600 MB memory cap.
- Deny list (checkout, payment, billing, account settings, buy/purchase URLs, and buttons whose text says buy, pay, order, subscribe, or similar): always refused (exit 3), with no override: Claude fills the cart and stops, and the user presses the final button in the login view ([decision 0045](../../wiki/decisions/0045-user-presses-buy.md)).
- Every action is logged as a JSON line (UTC time); text typed into password fields is logged as `***`.
- Kill switch: `stop-browser.sh` stops and removes the container (a stopped one would pin its image, #750) in under a second and locks it; `start-browser.sh` refuses until `--unlock`.

## First steps
Build the image and start the browser (needs podman):
```
cd modules/browsing
I=localhost/claude-browser
podman build -t $I .
./start-browser.sh
```

## Use
```
B="podman exec claude-browser"
C=/opt/control-browser.py
B="$B python3 -I $C"
$B open https://example.com/
$B text
$B shot /tmp/page.png
$B click 'a.next'
$B type '#q' 'search words'
```
Exit codes: 0 ok, 3 refused (deny list), 2 error.

## Stop
```
./stop-browser.sh
```

## Tests
```
sh tests/test_control_browser.sh
sh tests/test_start_stop.sh
sh tests/test_input_browser.sh
sh tests/test_forward_browser_log.sh
```
All use fakes (no browser needed).

## Login view input (input-browser.py)
The todo app's Browser live page (`/live`) lets the user tap the frame and type (to log in, and to press Buy, decision 0045). The app runs `input-browser.py` in the container with one JSON request on stdin:
```
{"do":"tap","addr":IP,"fx":F,
 "fy":F,"url":U}
{"do":"keys","addr":IP,"text":T}
{"do":"keys","addr":IP,"key":K}
```
K is Enter, Tab or Backspace. Exit 0 ok, 2 bad request, 3 refused (no remote address), 4 page changed. Typed text is never logged, only its length. Claude does not use this entry point; it uses `control-browser.py`.

## Log forwarding (#892)
The log volume is writable by the browser user, so a compromised browser could erase its tracks. `forward-browser-log.sh` copies new log lines to `~/.local/state/claude-setup/browser-actions.jsonl` (mode 600) as a byte copy (never re-parsed, so typed text stays `***`). It runs every minute as a clock user job in the 1-minute lane (`modules/clock/user-jobs-fast.d/forward-browser-log`, one copy per run, no loop; does nothing while there is no container; a tamper alarm exits 0 there because the health check owns the card) and at the start of `stop-browser.sh`, before the container is removed.

It reads the volume from the host (`podman unshare` plus the volume directory), not through the container: a compromised container cannot fake what the host reads, and it needs no new rights. It keeps a byte offset and the SHA-256 of the copied prefix in `browser-forward.state`. If the volume file is shorter than the offset or the prefix changed, it writes `browser-log-tamper`, keeps the host copy as it is and copies nothing more. The health check `browser-log-tamper` (alert path: one P1 card) fails while that file exists. After looking into it, `forward-browser-log.sh --accept` clears the alarm and starts a new baseline (the whole current log is appended again after the old copy).

## Not built yet
- Click test against the real container (only fakes so far).
- The "Browsing" board.

- `live_session.py`: per-session folder with meta.json and an atomic live.jpg for the live browser view (#3918, plan: wiki/plans/live-view-all-agent-browsers.md). Used by tools/run-app-flow (#3924, RAF_AGENT/RAF_CARD), tools/snap-live-app (#3926, LIVE_AGENT/LIVE_CARD) and the health checks take-app-page-shots.py and capture-pages-over-cdp.py (#3929, LIVE_AGENT/LIVE_CARD). Each caller guards every call: a live-view failure never changes its result. meta.json holds the owner pid; `start()` first deletes live.jpg in each sibling folder whose meta says not ended and whose pid is gone (os.kill ESRCH only; a missing pid or a permission error leaves it), so a SIGKILLed run does not keep its picture (#4152).
