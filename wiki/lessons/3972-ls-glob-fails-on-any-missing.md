# Lesson: `ls a.* a-*` exits non-zero if either glob has no match; use compgen -G (#3972)
Topics: shell-and-scripts testing

A "has a rotated copy" test with `ls "$f".* "$f"-*` flagged a log that did have `big.log-1`, because the unmatched `big.log.*` made ls fail. The clean-fixture test caught it. Use `compgen -G 'pattern'` per glob. Always give each check a clean fixture, not only a bad one.
