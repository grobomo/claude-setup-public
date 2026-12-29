# Lesson: text a button shares with the chat goes as a context block, never into the user's box (#3912)
Topics: comms-app testing

The receptionist treats the question box as the user's own words, so a pasted summary was not recognised. Send it as a separate field (`context`), show it as its own block, and let the server label it "not typed by the user". The static test pins the code; a mutation that writes `x.value=t` back fails it. **Lesson:** when the browser check is skipped (#694), keep the key facts in static checks so a mutation still gets caught.
