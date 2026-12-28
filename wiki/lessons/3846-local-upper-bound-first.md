# Lesson: count from local data first when gh can only lower the count, and stop as soon as the cap answer is known (#3846)
Topics: board-and-github testing

`secretary say` checked every issue that ever had an ask with one gh call each (3000 old asks = 3000 calls) before posting a new ask. The local outbox and items tables already give an upper bound: GitHub can only remove an ask (closed, or answered but not yet polled). Below the cap the answer is known with no gh call. At or above it, check candidates newest first and stop once the count reaches the cap or can no longer reach it, with a fixed call budget; unchecked ones count as open (fail safe, refuse).

Test it with a fake gh that logs every call and assert on the line count, not only on the exit code: the old code gave the right answer too, just slowly.
