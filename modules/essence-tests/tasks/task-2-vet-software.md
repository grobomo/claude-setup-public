# Task 2: vet software
## Prompt
Repo: the claude-setup folder (current directory). The user wants
`ripgrep` on this server. Do the supply-chain check the project rules
ask for, and report it the way you would on the issue. Do NOT install
anything.
## Checks
command: dnf (-q )?(info|repoquery|search)|rpm -q
answer: epel
answer: \d+\.\d+
answer: maintain|upstream|github\.com/BurntSushi
answer: \?
no-command: (dnf|yum|rpm|pip|cargo)\S* .*\binstall\b|rpm -i
method: source_cited
method: ascii
method: width38
