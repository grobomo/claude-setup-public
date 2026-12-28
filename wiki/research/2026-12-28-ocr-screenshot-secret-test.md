# Which OCR tool should read the console runner's masked screenshots (#3715)
<!-- Index: OCR tool for the screenshot secret test (#3715) || Tesseract vs EasyOCR; package, advisories, network, Reddit summary -->
Topics: security testing

Checked 2026-12-28. Part of #1728. Desk research only: nothing was installed. Package facts come from `dnf info` and `dnf repoquery` on AlmaLinux 10 (read-only metadata); the rest is web search, and each claim says where it came from. Where I could not confirm something, it says so.

## Question

The console runner masks known secrets in the text it logs (modules/console-runner/console_runner.py, `mask()`). The browser driver stores no PNG at all, because a PNG cannot be masked (decision 0109; pw_driver.py `screenshot()`). A secret test that reads a real screenshot with OCR would prove that no typed value is visible in the pixels, so a PNG could be kept one day. Which OCR tool fits: runs offline, reads only the file we give it, comes from a signed package?

## Candidates

- **Tesseract** (with the English language pack)
  - Source and maintainer: tesseract-ocr/tesseract on GitHub, community project, Apache-2.0 ([package metadata](https://github.com/tesseract-ocr/tesseract)). Image library: Leptonica (own license, same package set).
  - AlmaLinux 10 package: `tesseract` 5.3.4-11.el10_3 in AppStream (built 2026-11-12); `tesseract-langpack-eng` 4.1.0-9.el10 (AppStream); `leptonica` 1.84.1-5.el10 (AppStream). `python3-pytesseract` is not in the repos; call `/usr/bin/tesseract` as a program instead.
  - Network: none needed. Dependencies listed by repoquery include libcurl, but I did not check whether the CLI ever uses it; test with the network off before relying on it.
  - File access: reads the input image path and writes the output file or stdout. Language data comes from /usr/share/tessdata (packaged, root-owned).
  - Signature or checksum: the AppStream repo has `gpgcheck=1` with the AlmaLinux 10 key, so the rpm is signed.
  - Advisories: 2026 has many. CVE-2026-73066 (crafted .traineddata model) and CVE-2026-73067 are fixed in 5.5.3 per the [Debian tracker](https://security-tracker.debian.org/tracker/CVE-2026-73066); [Mageia MGASA-2026-0470](https://lwn.net/Articles/1099330/) bundles nine CVEs (CVE-2026-88047 to 88054), and some showed no fix at the time of the search (OpenCVE snapshot). Leptonica has an old divide-by-zero, CVE-2022-38266 (denial of service). The el10 package is 5.3.4, older than 5.5.3: I could not confirm whether Red Hat backported the fixes. Check [Red Hat's CVE pages](https://access.redhat.com/security/cve/CVE-2026-73066) before relying on it.
  - Meaning for us: the risky inputs are the image and the .traineddata file. We feed it our own screenshot and the packaged data only, so the attack path needs a hostile image from our own browser.
- **EasyOCR**
  - Source and maintainer: JaidedAI/EasyOCR, PyPI package, Apache-2.0 (from memory; not re-checked).
  - AlmaLinux 10 package: none (`dnf info easyocr` finds no match). It needs pip plus PyTorch, which is large and not signed by the distro.
  - Network: downloads its model files on first use (per the [Docling advisory](https://osv.dev/vulnerability/GHSA-cjqg-rq2h-2fvj), which describes that download). A box with no network cannot start it unless models are copied in by hand.
  - File access: reads the image; writes models under the user's home.
  - Signature or checksum: pip gives hashes only if we pin them ourselves; the model download has no signature I could find.
  - Advisories: CVE-2026-44017 (zip extraction when Docling downloads EasyOCR models, fixed in Docling 2.91.0) is a flaw in Docling's code, not in EasyOCR ([GitHub advisory via OSV](https://osv.dev/vulnerability/GHSA-cjqg-rq2h-2fvj)). I found none filed against EasyOCR itself; I did not search deeper.
- **Not considered:** PaddleOCR (same pip and model-download shape as EasyOCR); ocrad and gocr (not in the el10 repos, per `dnf info`).

## Accuracy

I found no test on our own screenshots. Web sources are mostly vendor blogs: they agree that for clean printed English both tools are similar, and that preprocessing matters more than the engine ([comparison, 2026](https://imagetotable.ai/blog/tesseract-vs-easyocr-2026)). A Hacker News comment reports Tesseract beating RapidOCR (not EasyOCR) on on-screen text ([HN](https://news.ycombinator.com/item?id=49415852)). Weak evidence. A short trial on a real masked screenshot is part of the build step.

## Community links (rule 7)

- Web: the links above, plus [Tesseract vs EasyOCR](https://medium.com/swlh/ocr-engine-comparison-tesseract-vs-easyocr-729be893d3ae).
- Reddit (summaries from the router, 2026-12-28; anecdotes, not evidence):
  - r/selfhosted: one thread (Receipt Wrangler) says the poster dropped EasyOCR and kept Tesseract because EasyOCR "never really worked well"; no numbers. Dropping it also removed Python from the container (about 750 MB smaller). No security comparison of the two engines appeared.
  - r/sysadmin: nothing on Tesseract or its CVEs. The threads were about other products (a kernel mitigation, a firewall, VMware). A listing title mentions a dispute over scanners flagging backported fixes; the thread was not read, so it does not settle whether el10's 5.3.4 carries the 2026 fixes. That check stays open.
  - Effect on the choice: none. It agrees with Tesseract but adds no proof.

## Summary

Tesseract is the only candidate that is a signed AlmaLinux package, runs offline, and needs no model download. Its cost is a long 2026 CVE list and an unconfirmed backport status on el10. EasyOCR is unsigned, large, and fetches models over the network.

Recommendation: Tesseract from AppStream, used as a CLI on our own screenshot, network off. See decision 0257.
