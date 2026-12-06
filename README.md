# BioShock-iOS — 0.3.0 Static Recompilation

Experimental ARM64 iOS foundation for the original 2007 PC game. Not a playable port or an official 2K product. No proprietary game files or third-party engine code are distributed.

## Local game import
Select a legally acquired original PC installation folder containing `Builds/Release/Bioshock.exe` and `Content/Maps/*.bsm` (not Remastered). The Steam depot layout is documented at https://steamdb.info/depot/7671/.
- Imports regular files from Builds and Content into an app-private generation directory; rejects symbolic links and case-insensitive collisions.
- Streams SHA-256 and copies in chunks of up to 1 MiB. Reads the copied files again before atomically activating their manifest.
- Preserves the previously installed generation on ordinary import failure. Interrupted imports can leave an inactive generation on disk; cleanup is not implemented yet.
- Persists file inventory, sizes, digests and limited package magic probes. Verify installed data checks the inventory and hashes against this local baseline, not an official release manifest.
- Matches the main executable against a single upstream reference fingerprint for GOG Classic 1.1 build 127339; not full module verification.
- Package magic is a diagnostic only, not a package parser. Unknown or truncated headers are recorded, not assumed incompatible.
- Requires enough space for both old and new copies during replacement. App-private data is excluded from backup; no game data is sent to GitHub.

## Build and validate
Run `swift test` on macOS (CryptoKit). Run `xcodegen generate` and open the project to sign on your own development team. GitHub Actions **iOS Static Recompilation Validation** is manual; unsigned IPA requires signing before device installation. The workflow and new tests have not been executed at publication time.

## Runtime research
- https://github.com/phys-winner/pc_decomp_bs1 — PC static recompilation. Evaluate reproducibility and license before integration.
- https://github.com/EddyGameDev/bioshock1-native-recomp — Xbox 360 recompilation; different inputs.
- https://github.com/FrostySL/deep-sea-runtime — engine reimplementation candidate.

## AOT experiment
The Python generator lifts a small original synthetic x86 byte sequence (MOV EAX immediate, ADD/SUB/XOR EAX immediate, RET) into C. SwiftPM compiles and statically links the generated C into the app. It is not a general x86 translator; flags, memory, calling conventions and control flow are unsupported. The device UI runs the fixture and checks its result against 186. No game code is included, no runtime code generation is used.

Run `python3 tools/test_aot_probe.py` and `python3 tools/generate_aot_probe.py --check` before `swift test`. The real game module is deliberately marked not linked.

Reference fingerprint source: https://github.com/phys-winner/pc_decomp_bs1/blob/main/config/inputs.example.json. The upstream project requires locally prepared lifted code, function catalogs, dependency modules and platform services that are not all available in a clean checkout. The iOS runtime must be ported and licensed separately before any game code can be linked.

Next gate: compile and run the synthetic module on an ARM64 iOS device, obtain reproducible authorized game module inputs, and implement/test the native host ABI. No game execution is implemented.
