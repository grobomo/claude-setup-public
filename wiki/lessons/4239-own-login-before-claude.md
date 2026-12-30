# Lesson: the customer's Claude must run as their own wheel login, so make it before installing Claude (#4239)
Topics: wiki-and-docs security

The quickstart logged in as root and installed Claude there, against the rule that Claude runs as a normal user. Step 7b now makes the login (useradd with wheel, a password for sudo, root's authorized_keys copied as root so a provider-field key also works) and tools/run-quickstart-ssh-steps proves it against a container: id -un, wheel in id -nG, .ssh 700, authorized_keys 600. A new login with no password is locked and sshd refuses it, so the password step is not optional.
