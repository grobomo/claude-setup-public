# Lesson: show the whole line the customer copies, never a rule that builds it from a value on another page (#4201)
Topics: security wiki-and-docs

The quickstart told the customer to join `I accept terms ` and the Version from another page; the recorder (#3608) refuses any other text, so every slip was a refusal. The setup issue already shows the full line, so the quickstart now says to copy it unchanged. tests/test_customer_terms_line.sh feeds the shown line to the recorder and fails if a build-the-line sentence comes back.
