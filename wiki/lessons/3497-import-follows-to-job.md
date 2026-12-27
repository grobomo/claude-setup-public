# Lesson: a CI job selector must follow Python imports, or a shared helper change skips its tests (#3497)
Topics: ci testing

Gotcha: tools/worker_card.py is imported by the router, but select-ci-jobs only read paths in text, so a change to it picked no routing job. Now "import X" in a job's tool adds tools/X.py (one level). Test the rule with a fixture and a real-workflow case, then mutate it.
