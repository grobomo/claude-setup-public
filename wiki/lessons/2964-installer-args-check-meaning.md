# Lesson: an installer must check that a positional argument means what it expects, not only that it is set (#2964)
Topics: testing shell-and-scripts

deploy-main ran installers with the argument `install`. install-leak-scan.sh stored it as OWNER and install-review-rcas.sh as REVIEW_ISSUE; both only checked "is it empty". The daily leak scan then listed no repos for days with no error.

- Check the shape (OWNER/NAME#N) or the effect (does `gh repo list OWNER` return a repo) before writing any config.
- Fail before the first write, so a bad call leaves nothing behind.
- Test it by copying the installer into a temp tree with stubbed neighbours (fake gh, systemctl), so the test never touches real units.
