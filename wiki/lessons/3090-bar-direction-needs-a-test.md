# Lesson: a "lower/higher bar" rule needs a test that fails on the wrong direction (#3090)
Topics: testing

Card #3087 wanted a dip-then-spike to score lower than Holt alone, but min() was used and the test asserted equal, so the wrong direction passed review. Assert the inequality the card states (assertLess), not equality.
