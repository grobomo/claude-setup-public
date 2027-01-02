# Lesson: share the whole top block in one module, or the pages drift apart again (#4796)
Topics: comms-app wiki

PR 4269 shared only the links row, so the wiki header still differed from the list's. Move every part (HTML, CSS, the JS hooks) into page_header.py and have each page call it; a test then checks that the wiki holds the list's buttons.
