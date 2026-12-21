# Lesson: run every check that can refuse before the first side effect, or a refusal leaves half a result behind (#1751)
Topics: shell-and-scripts security

approve-pr wrote the `.ok` approval file first and ran the evidence gate on the review text after it. A refused review exited, but the `.ok` stayed, so the sweep could merge a PR whose OK review was never posted. Fix: build the text and run the gate first, then write files and post. Test it by asserting the file is absent after a refusal, not only the exit code.
