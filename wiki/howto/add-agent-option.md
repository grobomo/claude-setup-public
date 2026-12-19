# Add a worker to the board Agent field (#665)
<!-- Index: Add a worker to the board Agent field (#665) -->

The board card field "Agent" is a single-select. A new worker account has no option in it until someone adds one, and `board agent N NAME` then warns "Agent has no option" (seen on #647, #655).

Command: `tools/board ensure-agent NAME` (lowercase letters, digits, `-`, `_`). It is idempotent: if the option exists (any case) it changes nothing.

Why it is not a one-liner: the GraphQL mutation `updateProjectV2Field` overwrites the whole option list. Its schema text says so: "provided values overwrite existing options, and existing options should be fetched for partial updates". An option sent without `id` is a new option, and cards on the old one lose their value. The option input documents the fix: `id` = "The ID of an existing single select option. Include this to preserve the option's identity during updates, preventing item field values from being cleared." (Read from the live schema with `__type(name:"ProjectV2SingleSelectFieldOptionInput")`; reference: https://docs.github.com/en/graphql/reference/mutations#updateprojectv2field.)

So `ensure-agent` reads every option (id, name, color, description), sends them all back with their ids plus the new one without an id, re-reads, and fails loudly if any old id is gone.

Where it runs:
- `tools/setup-worker-account USER` (step 8, as the manager; a failure only warns).
- `tools/route-act now|agent N WORKER`: when `board agent` fails, it runs `ensure-agent` and retries once.

Not proven live: the worker token cannot create a project (`createProjectV2` is refused), so the "throwaway project, two cards, add an option, values stay" proof must be run by someone whose token can. Tests use a fake gh that models "no id = new option, the card loses its value".
