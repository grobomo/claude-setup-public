# Second-family reviewer for plans (#259)
<!-- Index: Second-family reviewer (#259) || other-vendor review, privacy -->

Checked 2026-12-13. Question: should one plan review be done by a model from another company, and which one? Origin: #207 (same-family models go easy on each other).

## Summary

- The bias is real in research: LLM judges favour output from their own family. No study found is about plan or code review, so the size of the gain here is unproven.
- Most practical route: the Codex CLI (OpenAI) in read-only mode, or the Gemini API on a paid (billed) project. Trail of Bits already ships a Claude Code plugin that does this.
- Privacy decides it. Gemini free tier trains on and lets humans read what we send. OpenAI API does not train by default (30-day abuse logs).
- Recommendation: do not build the call yet. It needs an API key or login for a second vendor (a secret, a cost, and plans leave the server). That is a user decision. See [plan](../plans/second-family-reviewer.md).

## Evidence (research papers, 2026)

- [Play Favorites](https://arxiv.org/pdf/2508.06709): judges such as GPT and Claude score completions of their own family higher.
- [Great Models Think Alike](https://arxiv.org/pdf/2502.04313): similar models make correlated mistakes, which weakens oversight by a same-family reviewer.
- [Chain-of-Models](https://arxiv.org/pdf/2607.28636): a cross-family auditor helps, but which family works depends on the bias; not a full fix.
- Gap: none of these test plan or code review. A single data point shows the bias can reverse by topic.

## Community opinion (blogs and READMEs, not official docs)

Reddit could not be checked (blocked for my tools); this is from dev blogs only, so treat it as weak evidence.

- [Trail of Bits second-opinion skill](https://trailofbits.com/skills/second-opinion/): sends diffs to Codex or Gemini CLI, can compare both.
- [claude-codex-review](https://raw.githubusercontent.com/KamakuraCrypto/claude-codex-review/main/README.md): hands a plan to `codex exec` for a premortem.
- [Cross-model review write-up](https://weihaoqu.github.io/learnAIDoc/wiki/cross-model-code-review-claude-codex/) and [Steve Kinney](https://stevekinney.com/writing/codex-as-a-second-opinion): architecture and plan review is where a second model helps most.
- Warning from the same sources: Claude/Codex loops burn usage limits fast. Limit to one pass.

## Privacy: what the vendors do with what we send

- Gemini, unpaid: "Google uses the content you submit ... to provide, improve" its products; "human reviewers may read, annotate, and process your API input and output"; "Do not submit sensitive, confidential, or personal information to the Unpaid Services." Source: [Gemini API terms](https://aistudio.google.com/docs/terms), fetched 2026-12-13.
- Gemini, paid (billing-enabled Cloud project): prompts not used to improve products; kept a limited time for abuse and legal reasons. Same page.
- OpenAI API: "data sent to the OpenAI API is not used to train or improve OpenAI models" unless opted in; abuse logs kept up to 30 days. Source: [OpenAI data controls](https://developers.openai.com/api/docs/guides/your-data), fetched 2026-12-13.
- Codex CLI with a ChatGPT login follows the account's own data setting, not the API terms (not verified here; check before use).

Our plans are public-bound and sanitized (wiki rule: no secrets, hosts, personal data), so the content risk is low. The risk is leaking a plan that names a real host or a token by mistake. A send step must run a scan first.

## Options

```
Option        Privacy   Cost    Effort
------------  --------  ------  ------
Codex CLI RO  ok (API)  paid    low
Gemini paid   ok        paid    low
Gemini free   BAD       free    low
Local model   best      RAM     high
```

- Local model: the server has about 2.5 GB RAM (#262); too small for a useful reviewer.
- Not checked: current model names and prices. Verify on the vendor pricing page before choosing.

## Next

Rule 6 vetting of the chosen CLI (source, version pin, hash) is still to do and needs a user yes.
