# Lesson: a card type with no user-facing test needs its own close path that asks nobody (#4890)
Topics: board-and-github workers

A generic "verify asks the user" exit leaves every card the user cannot test open forever once the user stops getting asks: 116 manager-step cards piled up. Give such a card type a close command that takes kept evidence, posts one proof line and lets the normal QA close finish it. Check for cards whose only exit is an ask when the rule about asking changes. See [RCA 0225](../rca/0225-manager-step-cards-pile-up.md).
