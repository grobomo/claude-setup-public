# Lesson: a free-text field read by a filter needs a lint on its allowed words, or new words silently hide items (#1443)
Topics: workers wiki-and-docs

The planner read only plans whose Status started "planned" or "building". Plans written later started "reviewed", "accepted" or "draft ... review" and dropped out of the backlog without any error, so workers sat idle (#1440). Fix: one shared word list in the planner (OPEN and KNOWN) and a lint in tools/check-plan-phases that fails on any first Status word outside KNOWN. Pattern: when code filters on free text, keep the allowed words in one place and make CI refuse anything else, so drift shows as a red check instead of silence.
