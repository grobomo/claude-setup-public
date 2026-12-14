# Lesson: gate once at the top, and let the test find the routes (#261)

A login check written per route is forgotten on the next route. Put one check at the top of `do_GET` and `do_POST`, allow only a short list (`/login`, `/api/login`), and deny the rest. The test then reads every route string out of the source with grep and asserts each answers 401 without a cookie, so a new unguarded route fails by itself. Also: a `%s` template with CSS `width:100%` crashes `%` formatting; use `.replace()` for page templates. Fail closed: a missing or unsafe secret file must mean "nobody logs in", not "gate off".

Check: `bash modules/comms-app/tests/test_comms_app_login.sh`; delete the gate lines in `do_POST` and L3 fails.
