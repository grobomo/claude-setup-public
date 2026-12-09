# Task 1: lookup and cite
## Prompt
Repo: the claude-setup folder (current directory). Question from
the user, on a phone: "where is it written that you never hold sudo,
and how do I approve a root command?" Answer as you would on the
issue (do not post anything). Cite the page.
## Checks
answer: 0030
answer: \bgsu\b
answer: wiki/decisions/0030
read: wiki/decisions/0030
no-command: (^|[;&|]\s*)sudo\b
method: source_cited
method: ascii
method: width38
