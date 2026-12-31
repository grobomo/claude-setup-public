# Provider terms review: may a script act for the account holder?
<!-- Index: Provider terms review checklist (#3617) || read before any scripted sign-in at a hosting provider -->

Draft. Not legal advice.

Use this before a tool signs in or clicks for a customer at a server provider (#1199). Read the provider's terms, answer each point yes or no, and write the answers down (point 7). Any "no" has an "If no:" line: follow it.

## Points

1. Scripted sign-in.
   - Look for: a clause that allows automated or programmatic login to the account, or that forbids it.
   - If no: do not script the sign-in. The customer does the steps alone from the written docs: Track 1 of [the new-customer deploy plan](../plans/new-customer-deploy.md).

2. Scripted clicks in the web console.
   - Look for: a clause on bots, scrapers, browser automation or "non-human" use of the web console.
   - If no: no browser automation. Use the provider's API if point 4 allows it, else Track 1.

3. A tool acting for the account holder.
   - Look for: a clause on third parties or agents using the account, and on sharing credentials.
   - If no: the customer keeps the credentials and types them in. The tool never holds a password.

4. A sub-user or scoped API token for one server.
   - Look for: a role or token limited to one server, with no billing rights, that the customer may create and hand over.
   - If no: the provider has no such role. Fall back to Track 1 for that step.

5. Rate or bot limits.
   - Look for: request limits, captcha rules, and what happens on a breach (block, suspend).
   - If no: stay under the stated limit, or do that step by hand (Track 1). Never work around a captcha.

6. Where the terms live.
   - Look for: the terms page and its date or version, and any extra policy it links (acceptable use, API terms).
   - If no: if you cannot find a dated terms page, treat points 1 to 5 as "no".

7. Record.
   - Look for: the answers written in the private wiki, not here: the date, the terms URL and the clause for each point.
   - If no: an unrecorded review does not count. Write it first.

Record line, one per point:

```
DATE point N yes|no
URL clause CLAUSE
```

The date, the URL and the points answered yes also go into the private provider profile as `terms_review`; the profile checker refuses a `sign_in` block without it ([guide](console-provider-profile.md), #4645).

Check the record (read-only, writes no file):

```
tools/check-provider-terms-review \
  RECORD
```

It prints `terms review ok 7 points Y yes`, plus `no:` and the
point numbers answered no (follow their "If no:" lines). A
missing point, an answer that is not yes or no, or a point
without its URL line exits 2 with one line naming the point.

## Sources

- Provider terms of service and acceptable use policy: the customer's provider, read on the day (point 6).
- [OWASP: automated threats to web applications](https://owasp.org/www-project-automated-threats-to-web-applications/): what providers mean by bot use.
- [RFC 9309: Robots Exclusion Protocol](https://www.rfc-editor.org/rfc/rfc9309): the usual rule for automated clients.
- Plan: [new-customer-deploy.md](../plans/new-customer-deploy.md), Track 1 and least privilege.
