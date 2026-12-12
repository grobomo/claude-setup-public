#!/usr/bin/python3 -I
"""Wrap root.crt (public) in an iOS .mobileconfig so the phone can
install it: Settings > Profile Downloaded, then Settings > General
> About > Certificate Trust Settings > turn on full trust.
Step 4 of wiki/plans/https-private-ca.md (#183).
Usage: make-phone-profile.py root.crt > private-ca.mobileconfig
Refuses anything that is not one CA certificate.
"""
import base64, plistlib, re, sys, uuid

PEM = re.compile(rb"-----BEGIN CERTIFICATE-----\s+([A-Za-z0-9+/=\s]+?)"
                 rb"-----END CERTIFICATE-----")


def der_from_pem(data):
    found = PEM.findall(data)
    if len(found) != 1:
        raise ValueError(f"need exactly 1 certificate, got {len(found)}")
    return base64.b64decode(b"".join(found[0].split()), validate=True)


def profile(der, name="Private VPN Root CA"):
    pid = str(uuid.uuid5(uuid.NAMESPACE_OID, der.hex()))
    cert = {"PayloadType": "com.apple.security.root",
            "PayloadVersion": 1,
            "PayloadIdentifier": "internal.private-ca.root." + pid,
            "PayloadUUID": pid,
            "PayloadDisplayName": name,
            "PayloadContent": der}
    top = str(uuid.uuid5(uuid.NAMESPACE_OID, "profile" + der.hex()))
    return plistlib.dumps({
        "PayloadType": "Configuration", "PayloadVersion": 1,
        "PayloadIdentifier": "internal.private-ca." + top,
        "PayloadUUID": top, "PayloadDisplayName": name,
        "PayloadDescription": "Trust the VPN's own root CA. It can only"
        " vouch for .internal names and the VPN subnet.",
        "PayloadContent": [cert]})


def main(argv):
    if len(argv) != 1:
        print(__doc__, file=sys.stderr)
        return 2
    with open(argv[0], "rb") as f:
        der = der_from_pem(f.read())
    sys.stdout.buffer.write(profile(der))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
