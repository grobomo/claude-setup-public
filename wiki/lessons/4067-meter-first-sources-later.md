# Lesson: build a wait meter on a generic event row first, add each source reader later (#4067)
Topics: pain monitoring

The phase5 exporter already passes any journal entry of task `phase5-events` through as an event, so `manager_wait`/`manager_done` needed no new reader to be measurable. The detector and its tests could land alone; each fact source (review label, merge-sweep alert, flag, secretary item) is then a small follow-up that only writes rows. Check the exporter's pass-through path before writing a new reader.
