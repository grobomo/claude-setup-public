# Lesson: 844: a fixed bar at the top shifts every sticky row

- Pinning a bar at the top pushes the page header and every sticky row down by its height. The sticky rows chain their `top` off `--hh` (header height), so add the bar height to `--hh` in the one place that measures it, instead of editing each `top:calc(...)` (exact-string tests pin them).
- Observe the bar with the ResizeObserver, or `--hh` goes stale when buttons come or go.
- The comms-app JS is split over files (`app.js`, `top.js`): curl the right one in a string check.
