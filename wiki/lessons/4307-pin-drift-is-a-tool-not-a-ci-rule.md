# Lesson: a pin cannot name the commit of the PR that sets it, so check drift with a tool, not a CI rule (#4307)
Topics: testing deploy-and-services

A CI rule "pin equals main" would turn every set-up PR red until a second PR bumps the pin. A tool that lists the differing guide and builder files, and bumps on request, keeps the check cheap and the bump a deliberate step.
