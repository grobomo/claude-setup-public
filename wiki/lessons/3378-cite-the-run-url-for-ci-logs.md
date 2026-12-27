# Lesson: cite the Actions run URL for a CI log line; check-claims reads the failed-job log through gh (#3378)
Topics: board-and-github wiki-and-docs
<!-- Index: Lesson: cite the run URL for CI log lines (#3378) -->

A run page on github.com is JavaScript, so a plain fetch of it holds none of the log text and a quoted CI line was refused. For an actions/runs/N URL of a known repo (CHECK_CLAIMS_REPOS, default this clone's origin) check-claims now runs `gh run view N -R REPO --log-failed` and judges that text, under the same 20 KB head+tail cap. Rule: when a claim quotes a CI log line, put the run URL in Evidence. A run URL of another repo still goes through the URL allowlist (#1728).
