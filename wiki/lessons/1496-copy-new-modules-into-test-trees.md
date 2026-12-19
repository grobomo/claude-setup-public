# Lesson: a new import in a tool breaks every test that copies the tool into a temp tree (#1496)
Topics: testing shell-and-scripts

Several tests copy route-merge-green-prs and only the helper modules it needed into a temp dir. A new `import` made 3 of them fail with ImportError. After adding an import, grep the tests for a sibling module name (`grep -l merge_batch_tokens tests/*`) and add the new file to each copy line.
