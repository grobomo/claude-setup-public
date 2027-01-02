# Lesson: prove a click wiring with a browser test and a wrong-binding mutant, not a regex over the JS text (#4811)
Topics: comms-app testing

The #4805 tests matched header.js text with regexes, so a swapped variable binding (refresh wired to +) still passed (review of #4283). A short Playwright script, run with tools/check-comms-app-browser --run SCRIPT DIR, clicks each button and checks the URL after the navigation.

Gotcha: a mutant that wires nothing makes expect_navigation time out and crash the script. Wrap each tap in try and return "no navigation", so the mutant shows as clean FAIL lines ("refresh reloads the wiki page (got 'no navigation')") instead of a traceback. Also use the sandbox's Chromium (PW_CDP_URL) the way take-screenshots.py does; p.chromium.launch() looks for a browser the sandbox does not have.
