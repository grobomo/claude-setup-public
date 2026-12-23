# Lesson: take a sensor's threshold from the RCA's own evidence, not a round number (#2277)
Topics: testing deploy-and-services

RCA 0031 named the real kill line (earlyoom at 8% free RAM), so the resource-oom sensor defaults to 8%; the test uses the RCA's 53 MB figure as its pain case. A threshold traced to an incident is easy to review and to defend.
