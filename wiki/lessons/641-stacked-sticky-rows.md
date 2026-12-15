# Lesson: a sticky row under other sticky rows needs top = the sum of their heights, plus a rule for when one of them stops sticking (#641)

The list page already had four sticky rows (title, links, usage line, search bar), each with `top:` set to the measured heights above it (`--hh`, `--lh`, `--uh`, `--sh`, set by `hh()` in TOP_JS). The new icon row (`#ubar`) therefore sticks at `calc(--hh + --lh + --uh + --sh)`. Two traps: with a smaller `top` it slides under the search bar (both z-index 4, the later one in the page wins), and with "Hide search bar while scrolling down" on, the search bar stops being sticky, so a second rule (`body.list.shide:not(.sup) #ubar`) drops `--sh`, or a gap the height of the search bar opens above the row. A sticky row also needs an opaque background, or list rows show through it.

Also from this card: the server test pins exact JS strings, so moving one line broke three old checks (WA6, SA6, CS8). Before editing app JS, grep `test_serve_comms_app.sh` and `take-screenshots.py` for the line you change.

Check: `tests/test_sticky_ubar.py` (SU1) checks both `top` rules; the browser test scrolls 1500 px and checks the row top equals the search bar bottom.
