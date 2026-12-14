# Lesson: a status view reads another tool's DB read-only and fails to empty (#436)

The app now shows pending steps from the secretary DB (the same rows as `secretary pending`, format from PR 218 / #430: "gsu ID last -> #card", "deploy repo run N last -> #card"). The app only looks, so it opens the file with `mode=ro` (it cannot lock or change the secretary's data) and a 2 s timeout, and returns `[]` on any sqlite error. Why: the status call runs every 5 s on a phone; a missing table or a locked DB must not turn the whole status into a 500. Test PN1 proves it (no runs table: status still loads).

Gotcha: in the browser test, `cstat()` is not a global (app.js is a closure), so `page.evaluate("cstat()")` raises TypeError. Reload the page against the faked route instead.

Check: delete the `pending` key from the `/api/status` reply and run test_serve_comms_app.sh: PN1, PN2 and PN4 fail.
