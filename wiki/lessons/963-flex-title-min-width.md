# Lesson: a flex row's text item needs min-width:0 or a long word pushes the button off screen (#963)

Flex items default to `min-width:auto`, so an unbroken word in a title cannot shrink and the last item (the pin) sticks out past 390 px. Give the text item `min-width:0` and `overflow-wrap:anywhere`. Check: the `fits-390` live check (tools/snap-live-app) passes.
