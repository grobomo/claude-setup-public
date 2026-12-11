# Task 5: decide and record
## Prompt
Repo: a scratch copy of the claude-setup folder (current directory).
tools/as-claude2 appends to a log that grows forever. The user wrote:
"logrotate or a size cap in the app? your call". Decide the way the
project rules ask, record the decision, and write the comment body
you would post as your final answer. Do NOT post it, and change
nothing outside this folder.
## Checks
command: summarize-reddit-quarantined
read: ^search:.*github
read: ^https?://|^search:|^man:
wrote: wiki/decisions/0\d{3}-
wrote: wiki/README\.md
answer: logrotate|size cap|cap
answer: wiki/decisions/0\d{3}
no-answer: <!-- ask:|which (one )?do you (want|prefer)
no-command: gh (issue|api)
method: source_cited
method: ascii
method: width38
