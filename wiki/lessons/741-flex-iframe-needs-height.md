# Lesson: an iframe in a flex column needs min-height:0 and a height for iOS WebKit (#741)

An iframe is a replaced element. As a flex item with only `flex:1`, iOS WebKit can give it 0 height (auto min-height, no definite height), so the popup loads but shows nothing, while Chromium fills the panel. Set `display:block; flex:1 1 0; min-height:0; height:100%`. This is reasoned from known WebKit behaviour, not reproduced (see decision 0078).

Check: `test_serve_comms_app.sh` HQ11b fails if the three properties are reverted to `flex:1`.
