# Lesson: allowed-tools only pre-approves; disallowed-tools limits a fork (#4093)
Topics: security workers

In a skill, allowed-tools never blocks anything: Claude can still call unlisted tools under normal permissions. To limit a context: fork skill use disallowed-tools (docs: "With context: fork, it applies to the forked subagent's calls"). A specifier in a deny entry removes the whole tool, so a per-command Bash limit needs a settings deny rule. Source: code.claude.com/docs/en/skills.
