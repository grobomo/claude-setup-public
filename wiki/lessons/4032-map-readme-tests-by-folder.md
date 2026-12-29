# Lesson: map a README-name test to its folder, not to README.md (#4032)
Topics: testing

A test that checks a README names every sub-folder must run when a folder is added, so its local-tests.d conf maps the folder prefix. A README.md path runs it only when the README changes, so a PR that adds a folder skips it and main goes red (#1728).
