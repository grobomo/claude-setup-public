# Lesson: a test fake must set state the way the real call does (#1599)
Topics: testing

A sweep test set `ctx.last_err` by hand before the call, so it passed on a stale value. The real `TrainCtx.call` sets it on every call. Fix: the fake sets it inside `call`, and the code clears it before each call. Check: a mutation that removes the clear is caught by a stale-value test.
