# BioShock-iOS — 0.12.1 iOS Runtime Validation Build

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
Run `swift test` on macOS (CryptoKit). Run `xcodegen generate` and open the project to sign on your own development team. GitHub Actions **iOS Validation Build** supports manual dispatch and a push to main changing ci/BUILD_REQUEST.txt; unsigned IPA requires signing before device installation. The workflow and new tests have not been executed at publication time.

## Runtime research
- https://github.com/phys-winner/pc_decomp_bs1 — PC static recompilation. Evaluate reproducibility and license before integration.
- https://github.com/EddyGameDev/bioshock1-native-recomp — Xbox 360 recompilation; different inputs.
- https://github.com/FrostySL/deep-sea-runtime — engine reimplementation candidate.

## AOT experiment
The Python generator lifts a small original synthetic x86 byte sequence (MOV EAX immediate, ADD/SUB/XOR EAX immediate, RET) into C. SwiftPM compiles and statically links the generated C into the app. It is not a general x86 translator; flags, memory, calling conventions and control flow are unsupported. The device UI runs the fixture and checks its result against 186. No game code is included, no runtime code generation is used.

Run `python3 tools/test_aot_probe.py` and `python3 tools/generate_aot_probe.py --check` before `swift test`. The real game module is deliberately marked not linked.

Reference fingerprint source: https://github.com/phys-winner/pc_decomp_bs1/blob/main/config/inputs.example.json. The upstream project requires locally prepared lifted code, function catalogs, dependency modules and platform services that are not all available in a clean checkout. The iOS runtime must be ported and licensed separately before any game code can be linked.

## Native runtime foundation
- Native C host ABI v1 with version/structure-size checks and synchronous borrowed file-read callback; not the real game ABI.
- Bounded 32-bit offset arena, aligned bump allocation, range-checked reads and writes. The probe uses 64 bytes of non-executable storage; it is not an x86 address space implementation.
- Manifest-backed read-only VFS, case-insensitive lookup, Windows-style separators accepted, traversal/absolute paths and symlinks rejected. Reads are limited to 1 MiB, capped at EOF and checked against the stored file size. This assumes a private store and serialized writers; not a sandbox for untrusted native modules.
- Synthetic host test reads four original fixture bytes through the Swift/C callback and verifies their sum and AOT result. The device UI can also verify the installed manifest and read the first four bytes of an imported map through the same ABI.
- Neither probe interprets gameplay data or executes game code. No Win32 API exports, actual game entry point, audio backend or proprietary game module has been integrated. See below for the synthetic Metal backend.

Next gate: run the existing tests and compile on macOS, validate the fixture on ARM64 hardware, obtain authorized reproducible game module inputs, then implement the specific platform ABI required by that module. No JIT.

## Graphics compatibility foundation
A CPU-only Swift command recorder models a limited D3D9-inspired subset. It does not expose COM/IDirect3DDevice9, translate shaders, or implement a real Direct3D device. The recorder itself performs no GPU submission; the Metal fixture consumer below does.
- D3DFMT_A8R8G8B8 (21) / X8R8G8B8 (22): pitched little-endian BGRA upload, XRGB alpha forced opaque.
- INDEX16 (101) and INDEX32 (102), arbitrary vertex stride, indexed triangle lists with bounds validation (zero base vertex).
- Immutable draw snapshots: resource bytes, texture, depth/cull/blend state, clear ARGB. State is recorded, not rendered.
- Monotonic handles, release, begin/end/cancel frame, bounds and budget checks. The budget limits logical live and currently recorded resource bytes, not total process memory or returned frames retained by callers. Single-owner API.
- Original synthetic XYZ triangle and 1x1 texture form a reproducible frame for the Metal fixture consumer.
- Eleven Swift tests added; not executed yet. Real game module, Win32 graphics calls, shader translation, textures from actual game and rendering remain missing.

References: https://learn.microsoft.com/en-us/windows/win32/direct3d9/d3dformat and https://learn.microsoft.com/en-us/windows/win32/direct3d9/dx9-graphics-reference-d3d-enums.

## Metal rendering foundation
- Real Metal command encoding for the original synthetic frame: shared vertex/index buffers, BGRA texture upload, runtime compilation of original Metal shader source, indexed triangle draw, depth attachment, depth/blend/cull mappings.
- Offscreen BGRA8 render target and GPU-to-CPU blit using aligned rows. Wait for command completion on a worker task, inspect center and corner pixels with tolerance, and show the actual readback in SwiftUI.
- The current backend accepts only 12-byte float32 XYZ clip-space vertices and derives fixture UVs; it does not translate D3D9 shaders or support arbitrary game vertex layouts. It is not a swapchain or real-time renderer. The clockwise winding convention is fixture-specific; compatibility with game rendering is unverified.
- GPU tests skip on a host without a Metal device; a successful compile alone is not device validation. Six new Swift tests cover mapping, pixel bounds, triangle readback, odd-width row handling and invalid targets. No tests or builds have been run for this revision.
- Metal source compilation uses Apple's graphics API, not x86 CPU JIT.

Next: validate the build and actual GPU readback, add audio/media foundation, and resolve the still-missing real game runtime and graphics ABI before claiming game rendering.

## Audio and media foundation
- Bounded RIFF/WAVE PCM16 decoder, mono/stereo at 8–96 kHz, chunk padding, format and alignment validation. No compressed codecs.
- CPU mixer for up to eight compatible clips, per-clip and master gain, clipping protection. No resampling, spatial audio or streaming ring buffer.
- AVAudioEngine / AVAudioPlayerNode finite PCM buffer playback of two original diagnostic tones, volume control and stop on inactivity. The ambient audio session respects silent mode; audible output requires device verification.
- Imported standalone media candidate inventory reads only the first 12 bytes via the verified VFS; RIFF/WAVE, Ogg, Bink and ISO BMFF signatures are diagnostics, not decoders. No proprietary Bink playback, package audio extraction, video playback or game audio ABI.
- Eleven Swift tests added, including native stereo buffer conversion. No build or test run for this revision.
Next: touch controls and a real native module integration gate; current audio does not play BioShock resources.

## Touch and controller input
- Separate virtual movement/look sticks with radial dead zone and bounded axes. The input router combines touch and extended gamepad data per stick, touch taking priority above the dead zone; action holds are unioned and edge transitions tracked at sample time.
- Four abstract action pads (interact, jump, crouch, menu), fixed corresponding gamepad mappings X/A/B/Menu; sensitivity, dead zone, vertical look inversion and swapped stick placement persist via AppStorage.
- Dedicated SwiftUI sandbox updates an abstract position marker and camera angle readout. Polls the first connected extended GameController profile at a nominal 60 Hz while active; actual cadence is scheduler-dependent. Clears touch and router state on inactivity or disappearance. Very short transitions between samples or cancelled gestures may need further device validation.
- Eleven Swift tests added for normalization, input merge, edge detection and demo bounds. No compilation or test execution for this revision.
- This is not yet a game input ABI or camera implementation; no DirectInput/XInput compatibility or real game controller validation.

Next gate: compile and validate the accumulated iOS foundation, then resolve missing executable translation and the game module ABI. A boot screen or passing fixtures is not successful game boot.

## Boot diagnostics (0.9.0)
Run Startup Diagnostics from the app. A worker runs a serial, timestamped set of twelve checks with passed/failed/blocked/skipped statuses; the report can be viewed and shared as JSON. It performs synthetic AOT, native host, graphics, Metal readback, PCM buffer and input checks, verifies imported files against their local SHA-256 manifest, compares the main executable fingerprint and reads four map bytes through the ABI. It does not launch the game, play sound, test actual touch/controller hardware, or parse a level.
- Physical iOS ARM64 is distinguished from host/simulator execution. A skipped GPU cannot count as a foundation pass.
- A passing foundation is not a passing boot. Actual game module and game entry point gates are always blocked in this revision. Missing or duplicate gates cannot count as a complete boot.
- Six new Swift tests cover aggregation, CPU fixtures, missing inputs and JSON. GitHub Actions remains manual, with a test-log artifact and unsigned IPA. No tests or builds have been run for this revision.
- Next: run the accumulated validation workflow, fix any compilation failures and test the signed diagnostic application on a device. Prioritize obtaining a reproducible authorized real game module and its dependency ABI over adding more synthetic systems. Without this, gameplay compatibility cannot be established.

## 0.9.1 validation build
A single macOS 15 job runs the AOT generator checks, Swift tests, XcodeGen, ARM64 iPhoneOS Release compilation without signing, IPA integrity and bundle version checks, and uploads an IPA with SHA-256 checksum on success. Toolchain and test/build logs are uploaded even on failure when available. Ordinary source pushes do not trigger this workflow unless ci/BUILD_REQUEST.txt also changes. No game module has been integrated; this is a diagnostic application, not a playable release. GPU tests can skip on hosts without Metal. Physical device validation requires signing and installing the IPA separately.

## 0.9.2 physical device validation
The previous 0.9.1 retry 2 built and packaged successfully (run 47655942579).
This version adds a persisted, tester-driven device validation session. Start a new session from the checklist, return to the main screen and run Startup Diagnostics, run the GPU and audio probes, exercise both touch sticks, background/return and close/reopen the app. Record each observation and share the JSON report. The session persists across app launches. A physical ARM64 iOS target, passing current-session automated foundation checks and all six manual observations are required for device foundation confirmation; manual observations are self-reported, not automatically verified.
Device model identifiers, account identifiers and location are not collected. The OS version and GPU name are included; reports are shared manually. The IPA is unsigned and must be signed with a suitable development identity before installation. Six additional Swift tests cover the session logic. Device execution has not occurred in CI. The original game module is still absent; even a successful device foundation report is not a game boot.

## 0.10.0 game module integration gate
0.9.2 CI completed successfully (run 47826908219), not physical device validation.
The upstream PC project (https://github.com/phys-winner/pc_decomp_bs1) is Android-specific and requires locally generated lifted sources and other private build inputs. Its documentation identifies GPL-3.0-or-later code; no upstream implementation has been copied or linked here.
- Seven exact reference fingerprints from upstream config/inputs.example.json are checked against the installed inventory. This is not a complete list of external runtime dependencies.
- On a PC with legally owned GOG Classic 1.1 build 127339, run `python tools/audit_game_inputs.py "C:/Games/BioShock" --out runtime-input-audit.json`. This reads local files, checks sizes/hashes and lists ordinary PE32 import DLLs/symbols and entry RVA for matching modules. It does not execute or translate them; delay-load and dynamically resolved symbols remain unreported. Only share the metadata report, not game binaries.
- A build-time C adapter hook accepts a developer-owned, reviewed LocalGameModule.inc implementing uint32_t bs_local_game_adapter_abi(void). That file is ignored by Git and absent in the public build. The default reports ABI 0; even a present adapter is not proof of game code or successful boot. No runtime loading of code from imported files.
- Actual lifted code, x86 host/Win32 compatibility, required DLLs, Direct3D 10 and other real graphics/audio bindings and entry-point integration remain missing. The existing D3D9-inspired fixture is not sufficient. No successful game execution is claimed.
- Three Swift and four Python test definitions added. Run the tests and validation build separately. Ordinary source updates do not trigger CI. Next priority is real input audit output and a reproducible authorized lifting pipeline, not new synthetic gameplay features.

## 0.11.0 Windows host services
A statically compiled C host-service context implements read-only file handles, size, bounded seek, sequential read with EOF, context-local error codes, an aligned bump arena with checked memory reads/writes, and a monotonic session clock. It uses synchronous caller-supplied size/read callbacks; no filesystem paths are opened by the C layer. Limits: 64 handles, 1 MiB per read, 16 MiB arena. Handles are monotonic within a context. No writes, overlapping I/O, allocation free, thread-local errors, executable memory, threads, TLS, DLL loading, or actual Win32 ABI exports. A native fixture exercises independent cursors, invalid paths/handles, EOF, seek overflow, arena bounds and monotonic clock. The startup native host diagnostic now includes this fixture. Actual game/VFS binding to this new service context is not implemented.
Run `python tools/classify_imports.py runtime-input-audit.json --out runtime-import-coverage.json` after the 0.10.0 local audit. It marks ordinary imports that have related partial services, never as resolved symbols. Dynamic imports and actual ABI bindings remain unverified. Six Swift and two Python test definitions were added; no CI run requested. The real lifted module, platform dependency ABI, thread/synchronization semantics, Direct3D and media integrations remain blockers. Version 0.11.0 is a development milestone, not a playable release.

## 0.12.0 static DLL adapter registry
C registry for trusted statically linked adapter callbacks: up to 32 modules and 128 exports per module. Case-insensitive ASCII module names, optional .dll suffix, case-sensitive function names, ordinal-only exports, duplicate rejection, reference counts and explicit missing-module/symbol errors. Module handles are stable per registry, not Windows handles; releasing the last reference disables calls until reopened. The registry does not unload code. Callbacks use one uniform native signature (context, uint32 argument, uint32 result); it does not support arbitrary x86 signatures, PE relocation, forwarded exports, TLS, DLL entry points or runtime binary loading. The only registered test module is an original synthetic fixture. No Windows DLL or game module is linked, and no existing Win32-inspired service is claimed as a resolved export.
Run `python tools/dll_dependency_report.py runtime-input-audit.json --out runtime-dll-report.json` to group actual audited ordinary imports by DLL, consumers, names and ordinals, with partial host-service candidates. All modules remain explicitly unbound. No proprietary binaries or code are included. Eight Swift and two Python test definitions were added; no CI run requested.
Next: validate 0.12.0 and obtain actual local game input audit, then integrate real translated modules and implement their typed ABI adapters. Further synthetic compatibility milestones do not establish game launch.

## 0.12.1 runtime validation build
A single requested macOS 15 CI job validates all Python unit tests, deterministic AOT output, Swift/C tests (including the static module and Win32-inspired fixtures), and builds the unsigned ARM64 iOS diagnostic app. It verifies the bundle version, architecture, IPA ZIP integrity and SHA-256 checksum. Python, AOT, Swift, toolchain and compiler logs are retained when available. The trigger remains a change to ci/BUILD_REQUEST.txt on main or manual dispatch; ordinary source changes do not launch builds. The actual recompiled BioShock executable and DLLs are absent, and a successful build is not proof of game boot or device execution.
