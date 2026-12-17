# Lesson: keep the phone viewport in one constant so a width change is one line (#958)

take-screenshots.py had the width 390 as a literal in about 70 places (viewport, overflow asserts, a size table). Moving to 375 would have meant editing every one and missing some. PHONE_W and PHONE_H at the top now hold it.

Check: `grep -c 390 modules/comms-app/tests/take-screenshots.py` prints 0.
