# iOS Web Push requirements for phone alerts (#2746)
<!-- Index: iOS Web Push requirements (userVisibleOnly, firewall, TLS) (#2746) || answers the open phone-alerts check, master plan section 16 -->

Part of #1728 (phone alerts, #1730, decision 0150). Read-only research, checked 2026-12-24. Nothing was changed on the server. The master plan is not edited here; a later card closes its check.

## 1. Must every push show a notification (userVisibleOnly)?

Answer: yes. iOS has no silent push.

- Apple: "Safari doesn't support invisible push notifications. Present push notifications to the user immediately after your service worker receives them. If you don't, Safari revokes the push notification permission for your site." Source: https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers
- WebKit: "WebKit requires you as the developer to always show a notification; no silent push messages are allowed", subscriptions must set `userVisibleOnly: true`, and "if an event handler doesn't show the user visible notification for any reason we revoke its push subscription". Source: https://webkit.org/blog/16535/meet-declarative-web-push/
- MDN: `userVisibleOnly` means the subscription is only used for messages whose effect is visible to the user; Chrome and Edge reject `subscribe()` without it. Source: https://developer.mozilla.org/en-US/docs/Web/API/PushManager/subscribe

What a silent one costs: the subscription is revoked and the user must grant permission again. How many silent pushes are allowed is not in the official pages. A WebKit commit titled "Enforce silent push quota" says three, then the subscription is removed (search result snippet; the commit page itself was not opened). Developer reports on Discourse and Progressier say the same (community opinion, not official). The count may differ on newer iOS: unknown.

Rules for us (derived, not quoted):
- The service worker's `push` handler always calls `showNotification` inside `event.waitUntil(...)`, even for a malformed or empty payload (show a generic text).
- Never send a "data only" push (for example to clear the badge). The badge is set from the open app, not by a push; this fits the plan, where only two events push.
- A push that fails to decrypt also counts as no notification, so test with a real payload.

## 2. Outbound endpoints and ports, and our firewall

Answer: the server needs outbound HTTPS to `*.push.apple.com` (port 443). Apple says: "If your network infrastructure limits which URLs your server can access, allow access for `https://*.push.apple.com`." The server must send the TLS SNI extension; HTTP/1.1 and HTTP/2 both work; payload limit 4 KB; no Apple Developer account is needed. Source: the Apple page in section 1.

Not for the server: Apple's support page lists TCP 5223 and 443 or 2197 on Apple's own address block (see the page for the range) for Apple devices talking to APNs (source: https://support.apple.com/en-us/102266). That is the phone's side. The web push page names only `*.push.apple.com` and does not name 2197 for web push: unknown whether 2197 is ever needed there; 443 is what the page implies.

Checks on this host (2026-12-24, as the worker user, no sudo):
- `curl https://web.push.apple.com/` and `https://api.push.apple.com/` both completed TLS (verify result 0) and got HTTP 405 (a GET is not allowed; it proves the path is open). So outbound 443 to Apple works now.
- `firewall-cmd --list-all`, `nft list ruleset` and `iptables -S` all need root. `systemctl is-active firewalld` says active. The rule set itself is therefore not read.
- Inbound is a separate question: the phone must reach the app port. That needs the firewall rule list, so it is a sudo plan below.

Sudo plan (not run here; all read-only). Card #2797 turned it into the pinned script `modules/firewall-read/read-firewall-rules.sh` and the gsu steps file `wiki/queue/2797.steps`, which the user approves and runs with gsu (#417):
1. `sudo firewall-cmd --list-all`
2. `sudo firewall-cmd --direct --get-all-rules`
3. `sudo nft list ruleset`
Compare: is the comms app port open to the phone's network, and is there any outbound drop rule for port 443? Expected: no outbound rule needed, since outbound 443 already works.

## 3. Does iOS need a publicly trusted TLS certificate?

Answer: it needs HTTPS with a certificate the phone trusts; assume a public CA (for example Let's Encrypt). A self-signed certificate is not a safe plan.

- Service workers, which receive push, run only over HTTPS; only `localhost` is exempt. Source: https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API/Using_Service_Workers and `PushManager.subscribe` is "available only in secure contexts" (MDN page in section 1).
- Neither Apple nor WebKit pages say anything about certificates for push. Whether a user-installed and fully trusted private CA profile works for the Home Screen app's origin: unknown, not found in official sources. Community reports say service workers fail on untrusted certificates on iOS (community opinion, not checked here).
- The push messages themselves go from our server to Apple, which has its own public certificate. Our certificate matters only for the app origin the phone opens.
- A bare IP address cannot get a normal public certificate, so the origin needs a DNS name. Choosing the name and the certificate is a user/manager decision (a secret and a deploy), so it is not done here.

## 4. Other facts found

- iOS 16.4 or later, and the web app must be added to the Home Screen with a manifest `display` of `standalone` or `fullscreen`. Permission must be requested from a tap, and `subscribe()` called straight from that handler. Sources: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/ and the Apple page above.
- TTL header is required (`BadTtl` otherwise); `Urgency: high` asks for immediate delivery; a 410 means the subscription expired, so delete it.
- Reddit: not checked (no access). Add a Reddit-query on the PR if wanted.

## Still unknown

- Exact silent-push quota on current iOS.
- Private-CA trust for a Home Screen app.
- Whether port 2197 is ever used for web push.
- Our firewall rule list (sudo plan above).
