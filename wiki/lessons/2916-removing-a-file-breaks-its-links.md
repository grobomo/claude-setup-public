# Lesson: a tool that deletes a file must also fix the links to it, in the same commit (#2916)
Topics: wiki testing

The retire of 2782.steps failed the wiki link check because a howto still linked the steps file. Removing a file is a two-part change: the file and every reference to it. Do both in one commit, and test the result with the same checker CI runs (tools/check-wiki-links.py), not just "the file is gone".
