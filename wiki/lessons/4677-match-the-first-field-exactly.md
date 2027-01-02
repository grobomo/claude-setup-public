# Lesson: delete a list line by its exact first field, never by prefix (#4677)
Topics: security shell-and-scripts

A deletion tool that drops lines starting with `o/setup-a#7` also drops `o/setup-a#77`, another customer's line. `tools/forget-customer-records --issue-list` splits each line and compares the first field for equality; comments and blank lines stay byte for byte. The test keeps a `#77` line beside `#7`, and a mutation to a prefix match fails it.

Check: `bash tests/test_forget_customer_records.sh`.
