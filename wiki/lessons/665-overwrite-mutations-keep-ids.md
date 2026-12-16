# Lesson: a GraphQL "update options" mutation overwrites the list: send the old ids back (#665)

`updateProjectV2Field` replaces all single-select options. An option sent without `id` is a new option, so every card set to the old one silently loses its value. The schema says it in the field text (introspect `UpdateProjectV2FieldInput` and `ProjectV2SingleSelectFieldOptionInput`), not in the web docs page. `tools/board ensure-agent` sends every existing option with its id and re-reads to check.

Check: before using an update/overwrite mutation, read its input types' descriptions with `gh api graphql -f query='{__type(name:"...Input"){inputFields{name description}}}'`.
