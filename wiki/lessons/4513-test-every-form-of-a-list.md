# Lesson: when a parser reads a list, test each way writers start it, not only the way the code was written for (#4513)
Topics: testing

The numbered-list rule in tools/check-claims covered lines under an Evidence: header; "Evidence: 1. path" on the header line kept "1." as an entry and shifted every (evidence N) tag by one. Add a fixture per form (inline, own-line, N) and N.) and compare their outputs to each other.
