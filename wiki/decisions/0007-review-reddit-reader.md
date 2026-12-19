# 0007 Security review: reddit-reader
<!-- Index: 0007 Security review: reddit-reader -->

Date: 2026-12-06. Status: accepted 2026-12-06: option 1, with safeguards (user accepts the terms risk). Reviewed per global rule 6.

Tool: https://github.com/aebrer/reddit-reader, commit `271feefdbe127b4f90fcd6e4114210c1b1e7d4d0`
(latest, 2026-10-30). Purpose: let Claude read Reddit, which blocks Claude's web tools.

## Findings

**Source and maintainer**
- One author, 7 commits, created 2026-03-24, 12 stars, 1 fork, MIT license (GitHub API).
- Small and young: little community scrutiny. Author account dates from 2015.

**Code (read in full: ~600 lines of Python)**
- Network: only Reddit hosts (`gql-fed.reddit.com`, `www.reddit.com`). URLs are checked
  against a fixed list of Reddit hosts; redirects are not followed automatically.
- No file writes, no running other programs, no `eval`, no reading environment variables
  or home-directory files in the tool itself. Tokens are kept in memory only.
- `subprocess` appears only in the opt-in live tests.
- Verdict: **no malicious behavior found.**

**How it gets around Reddit's block**
- It presents itself as Reddit's official Android app: the app's client ID, an app
  User-Agent, and a Chrome TLS fingerprint (via `curl_cffi`), then requests an anonymous
  session token.
- This deliberately bypasses Reddit's controls on automated access. It likely breaks
  Reddit's terms (**UNVERIFIED**: terms not read). Reddit could block this server's IP.
- It uses an undocumented API, so it can break at any time (the README says so).

**Dependency: curl_cffi 0.17.0** (pinned)
- Popular (about 7,000 stars, since 2022, active). Ships prebuilt native binaries (a patched
  curl), which can't easily be reviewed. No provenance attestations on PyPI.
- Its own dependencies (`cffi`, `certifi`) are not pinned; no hash-locked install.

**Prompt injection**
- Reddit posts are text written by strangers. Feeding them to Claude lets strangers
  write text that Claude reads, and some of it could try to give Claude instructions.
  This matters most for unattended runs with push access.
- The tool's `SKILL.md` steers Claude to use it ("Web Search does not surface up to date
  reddit results, use this!"). Benign, but it shows skills shape Claude's behavior.

## Options

1. Install for interactive sessions only: pinned commit, own virtualenv, never in unattended runs.
2. Use Reddit's official API with the user's account and a registered app (**UNVERIFIED**:
   terms and free tier not checked).
3. User reads Reddit and pastes links or text; Claude analyzes.

## Official API check (2026-12-06)

Reddit blocks Claude's tools on `reddit.com`, `redditinc.com`, and `reddithelp.com`, so the
official terms could not be read. Secondhand only (blogs, several of them selling Reddit-data
services, so possibly biased), via web search:
- Free tier: 100 queries/minute per OAuth app, non-commercial only.
- Since late 2025 (Responsible Builder Policy), every app needs explicit approval first;
  approvals reportedly rare.
- Some sources say new requests stopped 2026-10-31 and remaining public access ends 2027-03.
  Sources disagree on dates.
Implication: option 2 is likely unavailable. The user can confirm in a browser at
https://redditinc.com/policies/data-api-terms.

## Recommendation

Option 2 or 3: they avoid the terms issue. If the user accepts that risk, option 1 with:
pinned commit, review of every diff before updating, hash-locked dependencies, interactive use only.

## Outcome (2026-12-06)

User chose option 1. Installed with: pinned commit, own venv, hash-locked dependencies
(`requirements.lock`), offline tests passing. Not yet allowed in unattended runs.
Proxy: `curl_cffi` honors `https_proxy`/`all_proxy` (libcurl reads them; see
`curl_cffi/requests/utils.py`), so traffic can be routed without code changes.
