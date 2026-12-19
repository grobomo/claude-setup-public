# Lesson: a route with an open PR must not depend on the card's labels (#1561)
Topics: router workers

The router freed every route whose card got a manager or blocked label, even a review route with an open PR. The PR then had no worker for conflicts. Only a closed card or a closed PR should end a review route. Gotcha: a "held" rule meant for new work also ran on rows that already own a PR.
