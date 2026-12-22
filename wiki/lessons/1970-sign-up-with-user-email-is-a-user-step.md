# Lesson: creating an account at an outside service with the user's email is a user step, even when the plan needs it (#1970)
Topics: security general

The phase 2 plan needed a Healthchecks account for the second alert channel (ADR 0168). Signing up means sending the user's email address to an outside service, and that needs the user's explicit yes (global rule: no personal details to outside services without approval). So the card asks the user to sign up in the phone browser; a gsu step then has the user paste the project API key and ping key into 0600 files, never shown. The manager makes the checks.

What to do: when a plan step needs an account, list it as a user step with the exact screen to use and the values to hand back (through a gsu step, never chat). Build and test everything else with a fake key meanwhile.

Check: before any sign-up, register or "create account" step, ask: whose email or name goes in? If the user's, it is a user step.
