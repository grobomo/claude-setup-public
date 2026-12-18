# Lesson: test a wrapper script with a fake ansible-playbook on PATH, so input checks are proven where ansible is not installed (#68)

The worker box has no ansible. The wrapper's job is to refuse bad input and hand clean values to ansible, so a stub `ansible-playbook` that records its arguments tests exactly that, with no root. Mutation: removing the name check made test 6 fail.

Check: the test asserts the stub was NOT called for every refused input.
