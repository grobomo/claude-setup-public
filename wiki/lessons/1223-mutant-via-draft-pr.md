# Lesson: when the local browser cannot run, prove a browser check with a mutant on a draft PR, and pick a mutant the offline tests miss (#1223)

Context: #1223 asked to run the #1187 scroll-place mutation in a real browser. In a worker account `tools/check-comms-app-browser` exits 3 (lesson 694), and worker tokens get HTTP 403 on `gh workflow run` (workflow_dispatch). The take-screenshots job runs on push to main and on pull_request only.

What worked:
- Item "screenshots": the latest green take-screenshots run on main already contains the check; `gh run download RUN -n comms-app-screenshots` gives `light-1119-sched-box.png` and `dark-1119-sched-box.png`.
- Item "mutation": push the mutant to a throwaway branch and open it as a DRAFT PR. `route-merge-green-prs` and `self-merge-pr` skip drafts, so even a green mutant cannot merge. Close it and delete the branch after the run.
- The pre-push hook runs the offline tests, so the card's literal mutant (delete the restore) is refused before push: that test already catches it. Use a mutant with the same runtime effect that passes the offline test (`scrollTop=st` -> `scrollTop=st-st`). Only the browser check can catch it, which is what the mutation is meant to prove.

**Lesson:** a mutation proves the check you aim it at only if the cheaper checks miss it; choose the mutant by asking which test it should get past.
