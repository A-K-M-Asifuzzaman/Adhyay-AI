# Offline reliability investigation

UI-05 reported `PathNotFoundException` for `rights.json.part` in `OfflineLibrary.entries`, at the call to `File.lastModified`. The archived failing run was recovered locally. Eight independent reruns of the unmodified withdrawal suite completed successfully. They did not exercise the specific file lifetime interleaving.

The inventory reads `Directory.list` asynchronously. It can receive a file entry after a writer has created that part and then stat the same entry after the file has been atomically renamed. This is a production bookkeeping race and does not require two test processes to share a fixture. The inventory also should not treat the rights ledger's staging file as a download part.

The [regression](../../apps/mobile/test/security/offline_scan_lifetime_test.dart) gives inventory a real filesystem entry, then renames the file before the inventory receives it. Both cases fail on exact `0cb0cad` with exit 1 and the same missing-stat exception. The cases cover `rights.json.part` and an aged download part. The post-fix offline, rights, publication and withdrawal group passed 49 tests with exit 0.

The [fix](../../apps/mobile/lib/core/content/offline_library.dart) excludes the ledger's staged file from download orphan scavenging, treats only the expected missing-file stat as normal, and rechecks download ownership after the await. A subsequent ledger write owns its staged filename, and account cleanup still removes staged material. Unexpected I/O errors remain observable. The change does not alter ledger verification, checksum and installation trust, the authorization generation, publication order, or withdrawal acknowledgment.

The deterministic test is the reproduction and regression evidence. Ordinary repeats alone cannot quantify device failure frequency across filesystems.
