# Lesson: a UX walk of a deck mocks the deck's API, so it neither depends on server state nor posts anything (#1264)

Topics: testing

The gsu and Verify decks read api/gsu-* and api/issue and post to api/reply. take-screenshots.py already mocks them with page.route; the walker flows reuse that recipe and clear the routes between flows (a flow that ends early would leave its mock behind). The swipe is a synthetic touch event, the same snippet as in the CI script.

Check: tests/test_flows.py asserts routes are set and cleared and that each swipe direction (up approve, right ok, left problem) is sent.
