# 227: let the allow-list of a wording test shrink

- What: a rename test listed files still to fix (an allow-list). Fixing them means deleting list entries, not adding.
- Why: the test then fails if the old word returns anywhere but history.
- Check: put the old word back in one file; the test must fail (done for #227).
