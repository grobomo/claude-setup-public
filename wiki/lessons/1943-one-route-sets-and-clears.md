# Lesson: in a no-NULL contract, clear an optional field by leaving it out of the request, so one route both sets and clears it (#1943)
Topics: testing

The hub contract has no null type (lesson 1820), so `{"hold": null}` cannot mean "clear". `POST /tasks/{id}/hold` takes `{"hold": "REASON"}` to set and `{}` to clear: the request has the same shape as the field it writes, and the validators need no new type. A separate `/unhold` route would have added a route, an event and a test for the same column.

Also: the existing test "every declared event is emitted" failed until the new route was called in it. Such coverage guards catch the half-done contract change; run them before writing the new test.
