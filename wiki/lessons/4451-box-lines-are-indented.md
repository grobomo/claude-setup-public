# Lesson: a test that edits a guide box must strip the 4-space indent first (#4451)
Topics: testing
<!-- Index: Lesson 4451: strip box indent before sed on guide boxes || tests -->

Guide boxes are indented four spaces in markdown. A `sed "s|^V=.*|..."` on the raw box matches nothing and the box runs with the placeholder values (the first run of the 5a test got a 404 from that). Strip the indent, then fill V, A, B. A real codeload tarball's top folder is REPO-REF (checked: claude-setup-public-main), so the 5b glob `~/vb/*/modules/vps-builder` matches.
