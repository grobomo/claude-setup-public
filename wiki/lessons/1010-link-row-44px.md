# Lesson: grow a tap target by trading its own spacing (margin, padding) for height, then re-check the chrome budget (#1010)
The link row under the title became 44 px high by dropping its bottom margin and padding, so the page grows by less than 44 px. The browser check asserts both the 44 px height and the #956 limit (300 px); on a low-RAM host it is skipped (#636), so CI is the first real run.
