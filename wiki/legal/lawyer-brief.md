# Lawyer brief: open business points of the customer pages
<!-- Index: Lawyer brief (#3621) || seven questions for a lawyer; each has Now and Decide -->

Draft. Not legal advice. Needs review by a lawyer before use with real customers.

Purpose: the customer pages (wiki/howto/customer-quickstart.md, wiki/legal/terms-and-risks.md and the assisted console consent page wiki/legal/assisted-setup-consent.md) leave business points open. This page turns each into one question to take to a lawyer. "Now:" says what covers it today. "Decide:" is the choice the owner must make before real customers.

## 1. Business entity
Which legal form do we sell under (sole trader, company), and who signs?
Now: none. terms-and-risks.md says "we" and names nobody.
Decide: the owner picks the entity (or none yet) and whether to sell before it exists.

## 2. Professional liability insurance
Do we need professional liability (errors and omissions) cover, and for what limit?
Now: none. No wiki page mentions insurance.
Decide: the owner picks buy cover first, or sell only to a few known customers without it.

## 3. Jurisdiction and governing law
Which country's law and which courts apply to a customer contract?
Now: none. terms-and-risks.md names no law or court.
Decide: the owner picks one governing law, or asks the lawyer for a default per customer country.

## 4. Contract with liability cap and indemnification
Do we sign a written contract with a cap on our liability and an indemnity from the customer for their own data and servers?
Now: wiki/legal/terms-and-risks.md, part "Acceptance record" (a comment "I accept terms vN"); no cap, no indemnity.
Decide: the owner picks the cap (for example fees paid) and whether a comment is enough or a signed contract is needed.

## 5. The no-warranty part
Is the "No warranty" text of terms-and-risks.md valid and enough where the customer lives (some places do not allow excluding all liability)?
Now: wiki/legal/terms-and-risks.md, part "No warranty" (as is, own risk, not liable for lost data, downtime or cost).
Decide: the owner accepts the lawyer's wording, or limits the claim to what the law allows.

## 6. Data the setup keeps
What customer data do we hold or see (setup issue text, acceptance record, logs shared for help), for how long, and what do we owe the customer?
Now: wiki/legal/terms-and-risks.md, part "What we keep": the setup issue, acceptance record and server IPs are kept until the customer asks for deletion; the action log and the page-text files are kept for the consent profile retention_days, then deleted.
Decide: the owner picks the retention time and a deletion on request, and whether any privacy law applies.

## 7. Assisted console consent
May one comment on the private setup issue authorize an automated browser to act in the customer's provider account with root-level effect on one server, and who carries the loss of a console mistake made inside the approved change lines?
Now: wiki/legal/assisted-setup-consent.md says console access means root access to that server; its acceptance line is a comment on the private setup issue. It names no cap, and Open there leaves the contract to the lawyer. Whether the provider allows scripted sign-in is a separate check: wiki/howto/provider-terms-review.md.
Decide: the owner picks whether that one comment is enough or a signed contract is needed, and who bears a console mistake made inside the approved lines (customer, us up to a cap, or shared).

## Sources
- Choosing a business structure (official small-business guidance): https://www.sba.gov/business-guide/launch-your-business/choose-business-structure
- Business insurance basics (official small-business guidance): https://www.sba.gov/business-guide/manage-your-business/get-business-insurance
- Our own draft terms: wiki/legal/terms-and-risks.md
- Community posts (opinion, not law): the two threads below, each marked opinion and tied to the question it informs. They are not legal advice and not law.
- Opinion, informs question 4: waivers are mostly documentation and a warning, "worth less than the paper" in court for some; the stronger advice is a real contract with a liability cap and indemnification, drafted by an attorney: https://reddit.com/r/msp/comments/oz7adj/when_clients_wont_listen_a_discussion_on/
- Opinion, informs question 7: MSP access should use named per-person accounts, never a shared admin login, with time-limited elevation and narrow scope; the thread is about Microsoft 365, not VPS consoles, so applying it here is our inference: https://reddit.com/r/sysadmin/comments/1tuthgd/am_i_overreacting_msp_using_shared_global_admin/
