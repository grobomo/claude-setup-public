# Lesson: a guard that reads a new log field is off until the field fills; compute it from fields already logged (#1728)
Topics: planner testing

cap_ask (#4039) needed 5 posted rows with the new item_s field. Six hours after the merge there were 4, so the cap never ran, and a 9-item ask timed out at 1500 s. Yet 148 older rows already had draft_s and keys, which give the same number. A test that seeds the new field hides the gap; also test the guard on rows written before the change. A timeout slot that is fixed per step must also be checked against the logged latency of that step (RCA 0053).
