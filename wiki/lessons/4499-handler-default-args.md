# Lesson: a Playwright route handler gets (route, request), so a lambda default arg is overwritten (#4499)
Topics: comms-app

`lambda r, d=data: ...` as a `page.route` handler received the request as `d`, and `copy.deepcopy` of it died with "cannot pickle TaskStepMethWrapper". Use a factory: `def handler(d): return lambda route, *a: route.fulfill(json=d)`. Check: the test prints PASS for every case.
