# Lesson: a planner that fills a tag onto untagged items hides a short supply; count only the model's own tags and let the owning step fill the gap (#3656)
Topics: planner testing

The fill loop in tag_pins made every untagged draft item a pin-of-N item, so the pin count always looked met even when the model drafted nothing for the pin. Tests built on untagged drafts then proved the fill, not the model. Fix: drop the fill, set pin_of in the test drafts, and add a case with untagged items that expects no tag.
