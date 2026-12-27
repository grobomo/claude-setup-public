# Lesson: check-claims reads only the first 20 KB of a source, so a true claim from a long doc page can come back "no" (#3387)
Topics: testing wiki-and-docs

Seen: on the research page for #3385, check-claims refused 9 claims cited to code.claude.com pages. All of them are in the docs (for example `.credentials.json` on Linux at authentication.md line 237, and "200 lines or 25KB" at memory.md line 39). The pages are 40-55 KB, and tools/check-claims caps loaded evidence at 20 KB.

Rule: when check-claims says "no" or "unclear" on a doc URL, grep the page's `.md` copy before you change the claim. If the text is there past 20 KB, report it in the PR as a false refusal from the cap, not as a wrong claim.
