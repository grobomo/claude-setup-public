# Lesson: every limit the validator enforces must also be in the schema and the prompt (#1224)

The review agent refused its first 3 briefs because validate() capped risk `why` at 200 characters while neither the JSON schema nor the system prompt said so (#1184). A model cannot obey a limit it was never told. When adding a check on model output, add the same limit to the schema (maxLength) and to the prompt in the same change, and make the refusal name the field and its length so the log shows what to fix.
