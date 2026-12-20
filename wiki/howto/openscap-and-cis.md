# What are CIS, SCAP, and OpenSCAP?
<!-- Index: What are CIS, SCAP, and OpenSCAP? -->

Written 2026-12-06. Short reference for [decision 0009](../decisions/0009-hardening-baseline.md).

## The one-line version

CIS writes the security **checklist**. SCAP is the **file format** that makes a checklist
machine-readable. OpenSCAP is the **tool** that checks a server against it.

```
 CIS Benchmark (the checklist,
   written by experts)
        |
        v
 SCAP content (the checklist as
   machine-readable files; for us:
   ssg-almalinux10-ds.xml)
        |
        v
 oscap (OpenSCAP's scanner) reads
   it, checks the server
        |
        v
 report.html: pass/fail per rule,
   with how to fix each failure
```

## CIS: Center for Internet Security

- "a 501(c)(3) nonprofit organization" (https://www.cisecurity.org/about-us).
- Publishes the **CIS Benchmarks**: "community-developed secure configuration recommendations",
  agreed through a "consensus process". Free "PDF download for non-commercial use"
  (https://www.cisecurity.org/cis-benchmarks-overview).
- There is a benchmark for "AlmaLinux OS 10 (1.0.0)" (https://www.cisecurity.org/cis-benchmarks).
- **Profiles:** each benchmark has levels. Level 1 = basic settings that rarely break
  things; Level 2 = stricter, may reduce functionality. (**UNVERIFIED**: from memory; CIS
  pages read did not define them.) The AlmaLinux 10 content on our server includes
  `cis_server_l1`, `cis_workstation_l1`, `cis_workstation_l2`, and `cis` (`dnf repoquery -l
  scap-security-guide`).

## SCAP: Security Content Automation Protocol

- "a suite of interoperable specifications for the standardized expression, exchange, and
  processing of security configuration and vulnerability information"
  (https://csrc.nist.gov/projects/security-content-automation-protocol).
- A US standard maintained by NIST (https://www.open-scap.org/).
- In plain words: a common file format, so any scanner can read any checklist.

## OpenSCAP

- "a collection of open source tools for implementing and enforcing this standard"
  (https://www.open-scap.org/).
- Main tool: `oscap` (package `openscap-scanner`). It "does not provide any security policies
  on its own" (https://www.open-scap.org/getting-started/); the checklists come from:

## SCAP Security Guide (ComplianceAsCode)

- The project that turns benchmarks (CIS and others) into SCAP files. Renamed from SCAP
  Security Guide to ComplianceAsCode in 2018; the package is still `scap-security-guide`
  (https://github.com/ComplianceAsCode/content).
- Produces three forms from each profile: SCAP data streams (for scanning), Ansible
  playbooks, and Bash scripts (for fixing).
- AlmaLinux ships it in its own `appstream` repository, with AlmaLinux 10 content.

## How we use it (planned)

```
sudo dnf install openscap-scanner \
  scap-security-guide
DS=/usr/share/xml/scap/ssg/content
oscap info $DS/ssg-almalinux10-ds.xml
sudo oscap xccdf eval \
  --profile cis_server_l1 \
  --report report.html \
  $DS/ssg-almalinux10-ds.xml
```

1. **Scan only.** The scan changes nothing; it writes `report.html`.
2. Read the failures. Decide rule by rule.
3. Apply chosen fixes as our own script steps, tested in a container first.

**Never run the generated fix-everything playbook or script blindly.** The project warns its
playbook "attempts to fix every selected rule" and labels it "THIS WILL CHANGE CONFIGURATION
OF THE MACHINE!" (https://github.com/ComplianceAsCode/content). Example risk here: CIS wants
SELinux enabled, which needs a relabel and reboot on this server.

The profile ID may need its full form (`xccdf_org.ssgproject.content_profile_cis_server_l1`);
`oscap info` lists the exact IDs.

## Why this over a random GitHub hardening script

- Comes from the distro's own repository (signed packages, maintained, matches AlmaLinux 10).
- Based on a published, consensus benchmark, not one person's opinion.
- Scans first, so we see what would change before changing anything.
