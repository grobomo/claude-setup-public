# Lesson: a setup guide should record acceptance with --from USER, so no line is typed by the operator (#5157)
Topics: security wiki-and-docs

The howto passed --line, so the operator could log an acceptance the customer never posted. Both recorders already read the customer's own comment with --from USER; the guide and its test now require that and refuse --line.

Check: bash tests/test_customer_setup_issue_doc.sh fails when either record box goes back to --line.
