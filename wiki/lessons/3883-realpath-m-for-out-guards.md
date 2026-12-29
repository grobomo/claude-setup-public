# Lesson: guard an output path with realpath -m, so symlinked dirs and not-yet-existing files are judged by where they land (#3883)
Topics: security
`realpath -m` resolves existing symlinked parents and tolerates a missing leaf, so one case-match on the repo root covers plain, `..` and symlinked-dir paths. Test the symlink route and the outside route, not only the plain one.
