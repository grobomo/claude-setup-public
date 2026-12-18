# Lesson: never set an EXIT trap that names a function local; use a script-level variable (#1249)

An EXIT trap runs after the function returned, so a `local` it names is unset and `set -u` aborts the trap with "unbound variable". Keep the path in a script-level variable, install one trap at top level that expands it with `${VAR:-}`, and clear the variable once the dir is removed.
