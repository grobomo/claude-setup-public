# Lesson: a customer step that matches a hash must print what the provider shows (#3738)
Topics: wiki-and-docs testing

The provider's key list shows ssh-keygen fingerprints, not our KEYHASH12. The undo page's key-list block now prints KEYHASH12, the SHA256 and the MD5 fingerprint per key, so the customer can match the provider's list. A test runs the block against real ssh-keygen keys.
