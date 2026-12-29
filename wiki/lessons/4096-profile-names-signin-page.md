# Lesson: a profile that drives a deny-by-default network filter must list every page the run opens (#4096)
Topics: testing security

The Playwright driver aborts any request outside net_allow. The shipped fake profile listed only the server page, so a real-browser sign-in could not load its own page. The sign_in block now names its page, and the checker requires it to fullmatch a net_allow entry (the logout_url rule). A test compares the shipped label and deny_labels with fake_console.SIGNIN_BUTTONS so profile and fake cannot drift.

Check: tools/check-console-provider on the fake profile, then a page outside net_allow exits 2 naming sign_in.
