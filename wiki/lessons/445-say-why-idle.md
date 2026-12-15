# Lesson: an "idle, nothing to do" log line must say why the queue is not empty (#445)

The router printed "idle, no worker-ok card in Queued" while cards sat in Queued: they lacked the worker-ok label, or a gate (P0, exam pass for hinted cards) held them back. The line looked like a bug. Now it ends with "(Queued: #5 no worker-ok; #6 held back ...)".

Pattern: when a filter turns a non-empty list into an empty one, log what each filter removed, not just the result.

Check: `bash tests/test_route_cards_to_workers.sh` (W1-W3).
