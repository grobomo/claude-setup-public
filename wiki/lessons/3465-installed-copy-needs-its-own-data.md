# Lesson: an installed copy must carry the files it reads, and a test must run it without repo paths (#3465)
Topics: testing shell-and-scripts

run_survey.py found render-consent by a repo-relative path (../../tools), so it worked in the checkout but not from /usr/local/lib. The install now copies the tool, template and profiles under one root, and the script prefers the sibling tools/ dir.
Check: the install test runs the installed copy with no --render-consent; dropping run_survey.py from the copy list fails it.
