# BioShock-iOS — 0.1.0 Native Foundation

Unofficial experimental starting point for an ARM64 iOS port of the 2007 PC game. This is not a playable port or an official 2K product. No game assets, executable, decompiled code, or runtime from other projects are included.

## What exists
- Native SwiftUI folder picker and Metal device availability query.
- Portable Swift game layout / x86 PE32 header inspector. Does not establish compatibility, identify a version, or execute the input.
- Synthetic unit tests.
- XcodeGen project definition and manually triggered macOS GitHub Actions workflow for an unsigned device IPA.

## Build and validate
Run `swift test` for the portable tests. On macOS with Xcode and XcodeGen installed, run `xcodegen generate`, then open `BioShockIOS.xcodeproj` and select your own development team to sign and test on a device. In GitHub Actions, manually run **iOS Foundation Validation**. The resulting IPA is unsigned and cannot be installed until appropriately signed. The workflow has not been run at creation time.

Select a legally acquired original PC installation folder with `Builds/Release/Bioshock.exe` and `Content/Maps`. Case-sensitive paths are intentional. The app only inspects the folder while the security-scoped access is active. It does not import or persist the game yet.

## Runtime research
- https://github.com/phys-winner/pc_decomp_bs1 — GPL-3.0-or-later; PC static recompilation. Clean checkout lacks prepared lifted code and other local inputs. Evaluate availability and provenance before integrating.
- https://github.com/EddyGameDev/bioshock1-native-recomp — Xbox 360 recompilation; different game inputs.
- https://github.com/FrostySL/deep-sea-runtime — GPL-3.0 engine reimplementation; partial campaign, Windows preview, possible separate iOS feasibility path.

## Next acceptance gates
1. Confirm real game build and exact binary fingerprint with a local owned installation.
2. Select a reproducible runtime path and comply with upstream licenses. No proprietary inputs in public Git.
3. Run a small actual native runtime module on a physical iPhone; no JIT.
4. Implement platform services and verified graphics/audio/input integration.
5. Verify real game frames, levels and saves on hardware; only then claim playability.
