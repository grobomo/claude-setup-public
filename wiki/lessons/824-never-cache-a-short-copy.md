# Lesson: never save a copy far shorter than the last full read (#824)

The app once showed 7 Verify and 11 Done cards instead of ~12 and 20, until a refresh. A cache that is rebuilt from a partial read keeps serving the partial list. Two guards, one per layer: `board` re-reads in full when a delta pass is under 80% of the last full read (`n_full` in the copy), and the app keeps its old list when the new one is under 50% (a second short list in a row is accepted, so a real mass move still shows). Also: one `per_page=100` page silently hides everything past 100; page until a short page.

Check: `bash tests/test_board_delta.sh` (D12, D13) and `python3 -I modules/comms-app/tests/test_board_list_short.py`. Each build logs `board list built: {...}` in the app journal; read it first on the next report.

A form box can keep old text after a back or forward trip (browser form restore), and a filter then hides most of the list. Clear it on load and on pageshow (#821). Log a guard that hides data at warning level (journald `<4>` prefix), or nobody sees it fire.
