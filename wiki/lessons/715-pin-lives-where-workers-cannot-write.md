# Lesson: a pin must live outside the owner's reach (#715)

A hash stored next to the file it protects (same dir, same owner) proves nothing: whoever swaps the file swaps the hash. The tar's pin therefore goes in a root-owned file under /etc, and the reader checks that file's owner and mode before trusting it. Check: tests 8-8c in tests/test_check_comms_app_browser.sh (writable or wrong-owner pin file refused).
