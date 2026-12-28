# 0257: Use Tesseract for the screenshot secret test (#3715)
<!-- Index: 0257 OCR for screenshot secret test || proposed, part of #1728 -->
Topics: security testing

Status: proposed 2026-12-28.

## Context
The console runner stores no PNG because a PNG cannot be masked (0109). A secret test that runs OCR on a screenshot would show whether a typed value is visible in the pixels. We need an OCR tool that is offline and signed. Facts: wiki/research/2026-12-28-ocr-screenshot-secret-test.md.

## Options
1. Tesseract 5.3.4 from AlmaLinux AppStream, run as a CLI.
2. EasyOCR from pip (PyTorch, model download).
3. No OCR: keep storing text only.

## Choice
Option 1, proposed. Nothing is installed by this record; installing needs sudo and a separate card.

## Why
It is a gpg-checked distro package, needs no network by design, and reads only the image we pass. EasyOCR has no el10 package and fetches unsigned models. Option 3 stays the fallback: it costs nothing but proves nothing about pixels.

Open before accepting: (a) whether el10's 5.3.4 carries the fixes for the 2026 CVEs; (b) a test with the network off; (c) a trial on a real masked screenshot to check it reads our font.

## Undo
Revert the PR. Nothing was installed.
