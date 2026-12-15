# Lesson: an idle worker with queued cards is never "normal"; question the reason (#612)

On 2026-12-15 all three workers sat idle for hours because the router capped usage at 90% weekly and usage was 91%. I saw "limits" in the heartbeat and wrote it off as "they resume after the reset". The user had to come to the terminal: unused quota is simply lost at the reset, so the cap only wasted it. A pause reason that a tool prints is a design choice someone made, not a fact of nature; check that the choice still serves the goal (keep workers busy) before accepting it. Second point from the same fix: I set my task line to "#612" before #612 existed, so the work had no card to learn from. Open the card first, then work.

Check: `tools/route-cards-to-workers` defaults ROUTE_MAX_5H/7D to 101 (decision 0072); `tools/doing "#99999 x"` exits 1 (#613). RCA: wiki/rca/0021-workers-idle-usage-cap.md.
