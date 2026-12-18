# Lesson: gate a disruptive action on a fixed, labelled list, and give tests the label (#1123)

The P0 stop pass now runs only for cards labelled gsu-failure, ci-red-main or security-alert. A fixed list is easy to test and to explain.
- **Lesson:** when a gate is added, every old test that relied on the open behaviour needs the gate's input (here a label); fix the fixtures, do not loosen the gate.
- **Lesson:** run the whole suite and mutate the gate (`if False:`); two tests failed, so the gate is covered.

Superseded by decision 0110 (#1143): every P0 stops all workers; the label gate is gone.
