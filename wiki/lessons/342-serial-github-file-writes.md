# Lesson: GitHub file writes to one branch must run one at a time (#342)

The user attached two photos to a new issue. The app uploads each picture as soon as it is attached, so the two uploads ran at the same time, and each one is a commit through GitHub's "Create or update file contents" API. Only the first arrived; the second failed and had to be removed and uploaded again.

Cause: each such call makes a commit on the branch tip. Two in parallel race for the same tip, and GitHub refuses one. The docs say so: "If you use this endpoint and the "Delete a file" endpoint in parallel, the concurrent requests will conflict and you will receive errors. You must use these endpoints serially instead." (https://docs.github.com/en/rest/repos/contents#create-or-update-file-contents). The server is threaded (ThreadingHTTPServer), so nothing stopped the overlap.

Fix: one lock (`CONTENTS_LOCK`) around every contents write, PUT and DELETE. A single-picture test never shows this; the test needs a fake gh that fails when two writes overlap, like GitHub does.

Check: any API that commits to a branch (contents, git refs) is called from more than one request at once? Then serialize it, and test with two requests in parallel.
