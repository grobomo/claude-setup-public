# Lesson: a terms Version label names one text only if a pin file and a test hold the page hash (#4501)
Topics: testing wiki-and-docs

The terms page text changed in #4404 and #4477 while its Version line stayed v1 (draft), so "v1" named several texts. wiki/legal/terms-versions.txt now pins one sha256 per version; tests/test_terms_version_pin.sh fails on any wording change without a new Version and pin line, and tools/record-terms-acceptance exits 2 for an unpinned page.
