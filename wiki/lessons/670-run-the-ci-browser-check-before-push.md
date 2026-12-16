# Lesson: give workers the CI check to run before push, or fixes are blind (#670)

Workers had no browser, so each comms-app fix needed a CI round trip of 7-20 min. With 2 fix runs per PR the cap hit before the bug was fixed (PR 396, 411, 448). The cheap fix was not a new test but a way to run the existing one locally: the #187 browser image offline, plus a read-only Playwright from a hash-pinned venv, and RAM admission before the run.

Two surprises: the browser image has no Playwright (the app-pages shots use their own DevTools script, which checks nothing), and worker accounts have no `tar`, so a repo copy with `tar | tar` fails there; use `cp -a`.

Check: when a check only runs in CI, ask who can run it before the push; if nobody, the fix loop is blind. A tool that copies the repo must not assume `tar`.
