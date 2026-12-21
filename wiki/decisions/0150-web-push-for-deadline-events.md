# 0150: Phone alerts by Web Push, only for deadline events (#1730)
<!-- Index: 0150 Phone alerts by Web Push, only for deadline events -->
Topics: comms-app

Status: accepted (manager, 2026-12-20; decision 0069: manager decides)

## Context
On #1730 (2026-12-20) the user wrote: "I added claude todo to home screen, can you enable badge notifications to alert me only when a deadline has arrived? Or if you finish early" and "No badges for anything else right now, only when a manager deadline has arrived or the manager's task for that deadline is ready early". "claude todo" is the comms app (modules/comms-app). WebKit: from iOS and iPadOS 16.4, a web app added to the Home Screen can get Web Push; the permission request must follow a user action such as a tap; the app badge works once notifications are allowed. Decision [0111](0111-totp-code-at-gsu-terminal.md) chose no push channel for gsu approvals.

## Options
- (a) Web Push and the Badging API in the comms app.
- (b) The ntfy app: push works, but the badge lands on the ntfy app, not on the comms app.
- (c) GitHub mobile notifications: they fire for every comment.

## Choice
(a), for two events only: a manager deadline arrived, or the task for that deadline is ready early. The badge shows the count; opening the app clears it. Until the hub exists (rebuild plan Phase 1), deadlines live in a small local store (`tools/deadline`); Phase 2 moves them into the hub. Decision 0111 stays: gsu approvals get no push.

## Why
- Only (a) puts the badge on the app the user added.
- (c) cannot be limited to the two events, and the user asked for "No badges for anything else right now".
- (b) adds a second app and a third-party service.
- Global rule 7: no community check for (a) against (b) and (c), since only (a) meets the ask (first bullet). The card does the check for the parts left open.
- Left to the card, after global rules 6 and 7: the push library (pywebpush, or own code on the distro's python3-cryptography), a TLS certificate iOS trusts, whether the firewall must allow Apple's push service (a gsu run if so), and the VAPID key pair, a new secret that goes to the user for approval.

Source: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/
