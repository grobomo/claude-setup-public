# Lesson: an apostrophe in a comment inside bash-embedded Python breaks the script (#1634)
Topics: bash python

tools/route-prs holds Python inside a bash single-quoted string. A comment like "GitHub's" ends that string and gives a syntax error far away. Run `bash -n FILE` after editing such a file and keep apostrophes out of the Python text.
