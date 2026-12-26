# Lesson: `git show REF:PATH | sha256sum` on a missing path prints a valid-looking hash of empty input, so check the path exists first (#3194)
Topics: shell-and-scripts security

A pipe hides the left side's failure: `git show` fails, `sha256sum` hashes nothing and prints `e3b0c44298fc...b855` with exit 0. A pin made that way looks real and only fails at the grant. Guard with `git cat-file -e REF:PATH || return 1` before hashing (or `set -o pipefail` and check the status). Seen while writing the R7 pin snippet in wiki/plans/pain-report-scores.md.
