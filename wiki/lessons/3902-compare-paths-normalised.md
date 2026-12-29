# Lesson: compare file paths after expanduser and normpath, never as plain strings (#3902)
Topics: deploy-and-services testing

A role default of ~/.ssh/authorized_keys can be written as $HOME/.ssh/authorized_keys or ~/.ssh/./authorized_keys; a string compare lets the operator's own key file pass as a customer's. Normalise both sides, and test each spelling.
