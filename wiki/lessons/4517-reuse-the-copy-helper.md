# Lesson: a new copy button should call the app's existing copyText helper, not navigator.clipboard directly, or a refused write shows nothing (#4517)
Topics: comms-app testing

The approve bar's "Copy link" (#4502) called `navigator.clipboard.writeText(...).then(d, function(){})`. When the browser refuses (plain http, no permission, headless CI), the reject handler did nothing, so the button stayed on "Copy link". The app already had `copyText` with an execCommand fallback (#133). It now takes an optional callback, so any button can show its own result.

Check: grep the page source for `clipboard.writeText`; there should be one caller, inside copyText.
