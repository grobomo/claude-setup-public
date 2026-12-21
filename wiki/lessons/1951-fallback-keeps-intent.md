# Lesson: when a target falls back to a default, carry the caller's intent another way (#1951)
Topics: board router

`board add --manager` fell back to the worker repo when no manager repo was set, and the "for the manager" intent was lost: the router could hand the card to a worker. A fallback must keep the meaning, here by adding the `manager` label the router already respects (#830).
