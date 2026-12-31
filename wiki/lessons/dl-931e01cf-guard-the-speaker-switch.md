# Lesson: a speaker switch needs a guard on who may flip it (#4359)
Topics: security workers

PR 3865 let say() skip checks when SECRETARY_SPEAKER=router. Any caller able to set that variable (or pass --as router) skips checks meant for the manager. When a mode switch relaxes a check, deny the switch for the party the check protects (here a PreToolUse hook on the manager's Bash). Code that sets it inside a tool runs outside the hook and keeps working (#4298).
