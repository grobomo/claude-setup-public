# Lesson: two gates for one rule drift

#830 changed the router to offer any card not labeled manager. route-start kept its own check (needs worker-ok), so the router offered #852 and route-start refused it every tick: a "start-fails" loop, worker idle.

**Lesson:** when a rule is checked in two places (offer and start), write it once (`worker_card.held_back`) and call it from both. Test both sides with the same card.

**Lesson:** a tool run from a copied sandbox (test "nomod") needs every module it imports copied too.
