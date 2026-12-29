# Lesson: when a link gets no answer, run the real fetcher once and name the failing step (#3837)
Topics: workers
<!-- Index: Lesson: prove the failing step (#3837) || run the real fetcher once -->
The Stack Overflow link failed with "HTTP 403" from the site itself: every guard in fetch-url-safely passed. Guessing at allowlists wasted a review round; one real fetch showed the step. Pin guard results offline (DNS stubbed), note the live result by hand.
