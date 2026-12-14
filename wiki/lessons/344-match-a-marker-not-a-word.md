# Lesson: when writers share one account, match an explicit marker, not a keyword (#344)

Card #340 marked a PR "the manager asked for changes" when a newer comment contained the word "change". The manager and the workers post from the same GitHub account, so the worker's own reply "Fixed: changed X" matched too, and the PR was hidden from review until its next commit. A keyword describes the topic; it cannot tell who is asking. #344 matches a line the manager adds on purpose (`<!-- manager: changes -->`), keeps two fixed prefixes as fallback, and rejects bodies that start with "Fixed".

A mutation also showed a weak test: "Fixed ... marker" passed even with the Fixed rule removed, because the marker was mid-line and never matched anyway. The test had to put the marker on its own line to depend on the rule it names.

Check: for each "never matches" test, remove the rule it names and see it fail; if it still passes, the input does not reach that rule.
