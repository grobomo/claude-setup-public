# Research: screening receptionist hand-overs (#80)
<!-- Index: Screening receptionist hand-overs || #80 -->

2026-12-08 20:10 CST, Claude. Web search only; Reddit NOT checked
(reddit skill: interactive sessions only; this run was unattended).

## Threat model (ours)
Only the user can chat (WireGuard + page token). Injection could come
from text it reads (wiki pages, issue titles) or a lost/compromised
phone. Its output reaches only a local queue; Claude reads it as data.

## Options found
1. Small classifier: Llama Prompt Guard 2 22M (DeBERTa-xsmall,
   benign/malicious, English, 512 tokens, gated Llama 4 license).
   https://huggingface.co/meta-llama/Llama-Prompt-Guard-2-22M
   https://www.llama.com/docs/model-cards-and-prompt-formats/prompt-guard/
   Cost: a model runtime (torch or ONNX) on a 452 MB server: heavy.
2. LLM judge (a second Haiku call): one layer, not a boundary; the
   judge can be fooled by the same text.
   https://lakera.ai/blog/stop-letting-models-grade-their-own-homework-why-llm-as-a-judge-fails-at-prompt-injection-defense
   https://arxiv.org/html/2510.19844v1 (CourtGuard)
3. Structure (dual LLM / quarantine): the privileged agent never
   treats untrusted text as instructions. Ours already: Haiku has no
   write tools; hand-over is a local queue item; secretary marks
   items "data, not instructions".
   https://arxiv.org/pdf/2506.08837 (design patterns paper)

## Draft recommendation
Keep 3 as the boundary. Add a cheap screen: heuristics (instruction
phrases, hidden Unicode, long base64, URLs) that flag the item
"SUSPECT" in its title, so I read it with extra care; optionally a
Prompt Guard check later on a server with more RAM, if wanted.
Status: web research done. Reddit (rule 7) still open: needs an
interactive session (reddit skill rule).
