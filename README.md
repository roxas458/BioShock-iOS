# BioShock-iOS — 0.2.0 Game Data Integration

Experimental ARM64 iOS foundation for the original 2007 PC game. Not a playable port or an official 2K product. No proprietary game files or third-party engine code are distributed.

## Local game import
Select a legally acquired original PC installation folder containing `Builds/Release/Bioshock.exe` and `Content/Maps/*.bsm` (not Remastered). The Steam depot layout is documented at https://steamdb.info/depot/7671/.
- Imports regular files from Builds and Content into an app-private generation directory; rejects symbolic links and case-insensitive collisions.
- Streams SHA-256 and copies in chunks of up to 1 MiB. Reads the copied files again before atomically activating their manifest.
- Preserves the previously installed generation on ordinary import failure. Interrupted imports can leave an inactive generation on disk; cleanup is not implemented yet.
- Persists file inventory, sizes, digests and limited package magic probes. Verify installed data checks the inventory and hashes against this local baseline, not an official release manifest.
- Exposes the executable SHA-256 for future exact-build matching; no trusted version database exists yet.
- Package magic is a diagnostic only, not a package parser. Unknown or truncated headers are recorded, not assumed incompatible.
- Requires enough space for both old and new copies during replacement. App-private data is excluded from backup; no game data is sent to GitHub.

## Build and validate
Run `swift test` on macOS (CryptoKit). Run `xcodegen generate` and open the project to sign on your own development team. GitHub Actions **iOS Game Data Validation** is manual; unsigned IPA requires signing before device installation. The workflow and new tests have not been executed at publication time.

## Runtime research
- https://github.com/phys-winner/pc_decomp_bs1 — PC static recompilation. Evaluate reproducibility and license before integration.
- https://github.com/EddyGameDev/bioshock1-native-recomp — Xbox 360 recompilation; different inputs.
- https://github.com/FrostySL/deep-sea-runtime — engine reimplementation candidate.

Next: validate a real game fingerprint and establish a reproducible native runtime module. No JIT or game execution is implemented.
