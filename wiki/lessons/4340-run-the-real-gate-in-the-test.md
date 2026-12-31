# Lesson: a test of text meant for a gate must run that gate, with a model stub that always says no (#4340)
Topics: workers testing

The #4333 tests stopped at the posted text. Running that text through tools/claim_gate.py and tools/check-claims showed the gate refused even an exact rca quote: its code pass knows only a plain "(evidence N)" tag and the #4133 `PATH:LINE says: "TEXT"` form for path:line entries.

- Stub the model to answer "no": then a pass proves the code path, not luck.
- Check the trigger fires: a line with no result word never reaches the hook, so a pass there proves nothing (my first exact case was vacuous).
- Write the poster's output in a form the gate already checks in code, instead of widening the shared gate.
