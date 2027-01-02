# Lesson: a theme asked again after its rule's date means the rule failed, so decide that in code, not in the model (#4994)
Topics: general testing
<!-- Index: Lesson: repeat after a rule = failed rule, date check in code (#4994) -->

- Let the model find the rule and its date; let code compare the date with the row times. The model cannot fabricate a "repeat".
- Copy quotes from the collected rows, never from the model output: the test checks each quote is a substring of real input.
- Fail closed: a garbled skeptic reply keeps no card.
