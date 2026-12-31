# Lesson: a text filter that runs before a section split must stop at the section header, or list entries that look like filtered lines vanish (#4435)
Topics: planner testing

The #4356 filter cut every numbered line as a planner item title, including "1. path:line" entries under "Evidence:", so the gate saw an empty part (wiki/rca/0107-planner-evidence-list-cut.md). Bound such filters with the same header regex the splitter uses, and test each list shape (inline and numbered).
