# Lesson: a rule about held tasks must be enforced at every layer that starts or counts work (#2267)
Topics: hub dispatcher

The hold lives in the hub, but the dispatcher, the claim route and the builds shadow each read the ready list on their own. Guard all three: the client skip keeps the log clean, the 409 stops any other claimer, and the shadow must not count what the dispatcher will never start. Test each with its own mutation.
