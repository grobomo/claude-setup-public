# Lesson: compare ast.dump of a function body (minus docstring) to find copy-pasted code (#3982)
Topics: clock

Hash each function's body with ast.dump so renames, comments and spacing do not hide a copy. Drop the docstring first and keep a size floor (6 lines), or tiny helpers flood the report. Run `tools/build-wiki-topics.py --check` for the topic name.
