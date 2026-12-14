# Combined pairing-file import (0.7.0 / 0702)

The reported fresh-install failure occurs when a valid combined-format input
is parsed without a protocol before the user's explicit protocol is applied.
The previous importer also persisted the original combined content into files
named for a single protocol.

The import manager now reads and normalizes a plist once, honors explicit
selection first, and uses an existing preference to resolve mixed inputs.
Onboarding and the generic iOS picker ask for a protocol when ambiguous; the
settings cards are explicit protocol selections. The iOS file-open handler
also prompts for ambiguous inputs when there is no preference. The stored
representation is the parser's protocol-specific result, written atomically.
Importing the other protocol preserves an existing preferred configuration.
Source files are never altered. No pairing validation or device authorization
is bypassed.

The regression harness compiles the actual manager and pinned parser with
synthetic plist fixtures and isolated filesystem/preferences. It covers mixed,
single, binary, malformed and wrong-protocol imports, preference persistence,
separate storage and preservation of the original. It runs in both the
standalone and combined IPA workflows. Native execution and real-device
acceptance remain pending; tvOS first-time ambiguous web upload is not part
of the reported iOS flow.
