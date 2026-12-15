# Lesson: a browser check that adds fixture state runs last and removes it (#463)

#463 needed a screenshot of an idle worker block. The screenshot run (modules/comms-app/tests/take-screenshots.py) shares one fake server and state dir across all checks, and earlier checks assert exact status contents ("one busy block, no Wake"). Adding a second Claude to the shared fixture (take-screenshots.sh) would change what those checks see, and Playwright is not installed on the worker server, so a break would show up only in CI.

So the new check writes its two status files itself, as the very last check, and deletes them in a `finally`. No earlier check can see the extra block, and a failure stays one named check ("#463: ...") instead of a cascade.

Check: grep the new check's function name in the script's main block; it must be the last `try:` before `browser.close()`, and its files must be removed in `finally`.
