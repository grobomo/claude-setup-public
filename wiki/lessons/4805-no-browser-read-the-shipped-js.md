# Lesson: with no JS engine, put the JS in one python file and test what ships (#4805)
Topics: comms-app wiki

A static wiki.js nobody tests breaks silently. Keep the wiring text in page_header.py (HEADER_JS), have the renderer write it out, and test the written file: it equals HEADER_JS, every id it reads exists in the header, and each click does its one job. Mutate the handler and the test fails. This is weaker than a browser click test: add that when a browser is available (CI take-screenshots).
