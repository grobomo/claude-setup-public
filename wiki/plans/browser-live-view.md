# Plan: live view of the browser (#187)
<!-- Index: Browser live view (#187) || done 2026-12-12 -->

Status: building: step 4 left (move the live folder after the browser gets its own Unix user). Steps 1-3 built 2026-12-12; the user chose option a on #187 (item 802): a CDP screencast page, not noVNC.

## Goal
The user watches what the #187 browser shows, live, from the todo app on the phone. It is view-only: watching cannot click or type anything.

## Facts (checked 2026-12-12)
- The browser container `claude-browser` is running (`podman ps`: Up 9 hours). It has no published port; the DevTools port 127.0.0.1:9222 exists only inside it (decision 0044).
- The running Chromium's own protocol spec (`/json/protocol`, read with `podman exec`) has `Page.startScreencast` (format jpeg|png, quality, maxWidth, maxHeight, everyNthFrame, maxFramesInFlight, sendLastFrame), the `Page.screencastFrame` event (data, metadata, sessionId) and `Page.screencastFrameAck` (sessionId). All are marked experimental, so a Chromium update could change them; the tests will catch that.
- `python3-websockets` is already in the container (Containerfile), so nothing new needs installing.

- Prototype (wip, 2026-12-12 13:51 CST), in the running container:
  - `startScreencast` on the tab Chromium opened at startup failed with "Not attached to an active page", even after `Page.enable`. On a tab made with `PUT /json/new` it works. So `live` makes a fresh tab and closes the startup one.
  - With two DevTools connections to one tab (one runs the screencast, the other navigates, the way Claude would), there were 5 frames in 6 s, and `live.json` followed the navigation to example.com. Each frame is a JPEG (starts `ff d8 ff`) of 9.8 KB at 480 px wide; I looked at it and it is readable.
  - `Page.call()` drops events that arrive while it waits for a reply, so `live` needs an event queue (done in the prototype).

## Design
1. `control-browser.py live DIR`: a long-running action. It starts a screencast (jpeg, quality 50, maxWidth 480, so it fits on a phone and uses little data), and for each frame:
   - writes `DIR/live.jpg`, via a temp file and a rename, so a reader never sees half a file;
   - writes `DIR/live.json` with the time and the page URL (deny-listed URLs are still shown: watching is not acting);
   - acks the frame.

   Chromium sends frames only when the page changes, so an idle page costs nothing.

   If the tab cannot screencast ("Not attached", the startup tab), `live` opens a fresh tab at the same URL and closes the old one. It retries the DevTools connection for 30 s, since Chromium may still be starting. `Page.call()` now keeps events that arrive while it waits for a reply (a queue), so no frame is lost.
2. `start-browser.sh` bind-mounts one host folder, `~/.local/state/claude-setup/browser/live`, into the container. It is mounted `:Z,U`: SELinux-labelled for this container and owned by the container user. The script makes it mode 755 first (`:U` keeps the mode), so this user can read the frames but not write them (tested in a throwaway container, 2026-12-12). Nothing else from the host is visible. The script then starts the live action with `podman exec -d`. `stop-browser.sh` (the kill switch) stops the container, which stops the live view too.
3. comms-app adds a `/live` page, behind WireGuard like the rest of the app:
   - an `<img>` that reloads `/live.jpg` about once a second;
   - the URL and "updated N s ago";
   - "Browser off" when the frame is older than 15 s.
     Heartbeat (found live, 2026-12-12): an idle page sends no frames, so the live loop refreshes live.jpg's time every 5 s; the image is still current. "Off" now means the loop stopped. Test: "idle page -> live.jpg time refreshed".

   There are no input handlers, so it is view-only by construction. A link to the page goes in Settings.
4. Later, after the browser gets its own Unix user (the pending gsu plan), the folder moves to `/srv/claude-browser/live`, readable by the claude user's group. The page does not change.

## Not in scope
The login view, where the user taps on the phone to log in or press Buy (decision 0045), is a separate step. It could reuse this page, with taps sent as input events, but it needs its own security review.

## Tests
- Unit test with a fake page: frames are written atomically, acked in order, and the URL is recorded.
- Live: run `live` for 5 s on example.org, then check that `live.jpg` is a JPEG under 100 KB.
- comms-app: `/live` returns the page; `/live.jpg` serves the newest frame; a stale frame shows "Browser off"; the page has no form, input or click handler.
- Break on purpose: drop the ack, and check that the frame test fails (Chromium stops sending frames after maxFramesInFlight).

## Undo
Remove the `live` action, the bind mount and the `/live` route, then delete the folder with `podman unshare rm -rf` (it belongs to the container user).

## Phases
1. `control-browser.py live DIR`: screencast frames to live.jpg and live.json (built: #187, 2026-12-12).
2. `start-browser.sh` bind-mounts the live folder and starts the live action (built: #187, 2026-12-12).
3. comms-app `/live` page, view-only (built: #187, 2026-12-12).

Not a worker phase: step 4 (move the live folder to `/srv/claude-browser/live`) waits for the browser's own Unix user, which is a gsu plan, so no worker card comes from it.
