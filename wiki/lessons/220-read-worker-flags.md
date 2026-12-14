# Lesson: a worker FLAG nobody reads loops forever

**Lesson:** when a worker cannot finish a card it writes a FLAG and the router unlabels the card. If the manager never reads the flag, relabelling the card just sends it to the next worker, who flags it again. #220 went round three times.

Check: after relabelling a card, look at its last flag first:

    F=~/.local/state/claude-setup
    W=$F/worker-flags.jsonl
    grep "\"card\": 220" $W

Fix the brief (or split the card) before relabelling. #352 makes the Stop hook show new flags.
