# Lesson: gate a refill step on the symptom (a starved worker), not on a proxy count (#994)

The router's standing-work step ran only when no worker-ok card was Queued. That list also counted blocked cards and parents with open sub-cards, so on 2026-12-17 three workers sat "no-cards" while the filer never ran. A starved worker already means nothing was routable to it, so the extra test could only hide the case it was meant to fix.

Check: a test board with blocked and parent cards plus a starved worker must still file a card (ST5 in tests/test_route_cards_to_workers.sh).
