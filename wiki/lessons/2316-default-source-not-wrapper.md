# Lesson: a producer the shared runner calls with no args must read its real source by default; a test wrapper that supplies args hides that it never works live (#2316)
Topics: testing pain

- #2305's e2e test wrapped idle-with-work to pass args that tools/fill-pain-inputs never passes, so the test was green while the live run could not fill the input.
- Fix: no args = read the real log in the state dir (env override for tests); args stay as a test override. Test the no-arg path through the real runner and the real producers dir.
