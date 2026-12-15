# Lesson: a timer that forces a full redraw wipes every other button's state (#641)

After Stop all / Resume (and a per-row stop), the app polled `api/status` every 3 s for 2 minutes and cleared the cache key (`CSK=""`) each time, so `#cstat` was rebuilt even when nothing changed. Any button inside it lost its state: a Wake button that just showed "Failed (429), retry" went back to "Wake" within 3 s. The browser test (#313) passed on main only by timing luck; PR #443 added 300 ms of scrolling earlier and the redraw landed in the 200 ms check window.

Rule: force a redraw only while the thing you wait for is still busy (`if(document.querySelector("#stopbar button.busy"))CSK=""`); after that, redraw on data change only. When a browser check fails with a control back in its fresh state, look for a redraw, not the control's own code.

Same card: two globals shared the name `WK` (#313 wake times, #544 worker list), so every redraw erased the "Wake sent" memory. Grep `var NAME` before adding a global in the one-file app JS.

Check: `test_serve_comms_app.sh` WK8; reverting either fix makes it fail (run-mutation, 634/1).
