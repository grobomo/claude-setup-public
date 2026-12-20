# Lesson: gate a poster in the poster, not only in the tool it calls (#1698)
Topics: security testing

A poster that calls `secretary say` is gated only while SECRETARY is the real tool, and an env exemption (CLAIM_GATE_MACHINE) set by one poster leaks to any child. answer-flag and hand-merge-pr now call the claim gate themselves, and the exemption variable is gone, so a fake secretary in a test cannot hide a missing gate. Fixed text that says "merged" states a result: cite the PR as Evidence instead of exempting the poster. A cached model "yes" hides a later "no" test: use a fresh CHECK_CLAIMS_STATE per verdict.
