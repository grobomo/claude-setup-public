# Lesson: a page that fills a panel in the background needs a reload loop in the screenshot tool (#1734)
Topics: testing monitoring

The /stats Flow panel is computed in a thread, so the first load after a restart says "Flow: loading". A one-shot screenshot then looks broken to the health check. Reload until the text is gone, with a cap. Mutation: disable the loop and the two new tests fail.
