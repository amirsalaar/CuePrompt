# Lessons

## Never swap an AVAudioEngine tap while the engine is running

`removeTap(onBus:)` + `installTap(onBus:)` on a running engine is a use-after-free: AVFAudio
frees the old block on its RealtimeMessenger queue while CoreAudio's render thread can still be
dispatching through it. It surfaces as `EXC_BAD_ACCESS` / `SIGSEGV` with `pc: 0x0` and
`(Instruction Abort) Translation fault` on thread `com.apple.audio.IOThread.client` — a jump to a
null function pointer, with no frames of ours on the crashing thread. Install the tap once before
`start()`, and put a thread-safe indirection behind it for anything that needs to change.

Reading a crash like this: the faulting thread only says "the tap vanished". The cause is in the
*other* threads — one installing a tap, one running `_Block_release` on the old tap block.

## Verify a concurrency fix with `swift test --sanitize=thread`

A lock-vs-no-lock difference usually won't fail a normal test run; the race just doesn't happen.
TSan makes it deterministic. Worth confirming teeth by temporarily removing the lock and checking
that TSan *does* report the race, then restoring — otherwise the test proves nothing.

## Ranges built from two tokenizations trap at runtime

`cursorPosition..<index.wordCount` is a crash, not a mismatch, when the bounds come from
different word arrays — Swift traps with "Range requires lowerBound <= upperBound". It stayed
hidden because it only inverts once the cursor passes the *shorter* array's length, i.e. at the
end of a long script. Symptoms that look like "random crash after a while" are worth checking
for range construction on a hot timer path. Keep one index space (`displayWords`) and clamp at
the boundary as well as fixing the source.

## Timers whose only invalidation is `deinit` never stop

`PrompterTextCoordinator` scheduled a 60fps Timer in `updateNSView` and invalidated it only in
`deinit`, so it kept running while paused, collapsed, or hidden. For `NSViewRepresentable`, tear
down in `dismantleNSView` — it runs when the view leaves the hierarchy, rather than waiting for
SwiftUI to release the coordinator.

## Don't resolve state inside a detached Task you're tearing down

`Task { await activeProvider?.stopListening(); activeProvider = nil }` reads the property when
the Task *runs*, so a stop-then-start sequence stops the new object. Capture the reference
synchronously, then await the captured value.

## No crash report means look for a hang

`~/Library/Logs/DiagnosticReports` had no `.ips` for the app at all, which pointed away from a
signal crash toward a main-thread stall — and the app has two always-on timers plus a hot mic to
account for. (The real crash turned out to be a Swift trap, which also may not leave a report.)
Also note `/tmp/cueprompt-debug.log` gets written by the *test suite*, so a stale log there is not
evidence about the running app.

## `spctl --assess --type open` on a DMG checks the DMG's own signature

Notarizing and stapling an unsigned disk image is not enough: `spctl --assess --type open
--context context:primary-signature` answers `rejected` / `source=no usable signature`. The
image has to be `codesign --sign "$IDENTITY" --timestamp`ed before it is submitted. (Whisp2's
DMG is signed but never notarized, so it reports `Unnotarized Developer ID` — a signed image
with no ticket.)

## `swift build --arch arm64 --arch x86_64` can exit 1 on a good build

SwiftPM 6.1.2 (Xcode 16.4, macOS 15 runners) returns **1** for universal builds while still
writing a valid binary. Measured on a probe workflow: `build_rc=1`, `lipo -archs` = `x86_64
arm64`. That is why the release workflow had a bare `|| true` around the build — it hid the
status instead of explaining it. Validate the artifact (`-f`, `lipo -archs`, later `codesign`)
and report a nonzero exit as a warning, not as success-by-assumption.

## `SFSpeechAudioBufferRecognitionRequest.append` retains the request asynchronously

A weak reference to the request is not nil immediately after `append` returns: SFSpeech hands
the buffer to an internal queue that keeps the request alive past the caller's autorelease
pool. `testSwapDuringAppendDoesNotDeallocateInFlightRequest` asserted `weakRequest == nil`
synchronously and passed for months, then failed on every CI run after a runner image update
(local runs still passed — pure timing). Poll with a bounded deadline instead; the assertion
keeps its teeth because a sink that actually retained the request would never release it
(verified by temporarily making `setRequest(nil)` keep the old reference: the test fails after
the 5s deadline).

## A `.cer` from the developer portal cannot sign anything

It is the public certificate only. The private key never leaves the keychain that generated
the CSR, so CI needs a `.p12` exported from **Keychain Access → My Certificates** (where the
cert and key are paired). `security find-identity -v -p codesigning` on the export machine is
the check that the key is actually there. Exporting from the **Certificates** tab, or using
the downloaded `.cer`, produces a `.p12` that imports but yields no identity.

## `notarytool submit --wait` can exit 0 with `status: Invalid`

Checking the exit code alone will happily publish a rejected build. Assert
`jq -r .status == "Accepted"` from `--output-format json`, then staple, then
`stapler validate` and `spctl --assess` — each catches a different failure (no ticket,
ticket not attached, Gatekeeper still refusing).

## The stapled notarization ticket is a file, not an xattr

`stapler staple` writes `Contents/CodeResources` into the bundle, so `cp -R` into the DMG
staging dir keeps it (verified against the notarized Whisp2 app: `stapler validate` passes
after a plain `cp -R`). `ditto` is still the right tool for the release `.zip` because it
preserves the rest of the bundle metadata.

## Never push code straight to `main`

`.github/workflows/release.yml` fires on every push to `main` that touches a non-`.md` file: it
tags `v$VERSION`, signs, notarizes, and publishes a **public** GitHub Release, auto-bumping the
patch if the tag exists. Branch and PR for anything that isn't a root-level markdown edit.

## SwiftLint: probing with an out-of-tree config silently lints nothing

`swiftlint lint --config /tmp/probe.yml` where the config has relative `included:` paths resolves
them against the config's location, not the repo — it reports "0 violations" instead of erroring.
When probing rules with a temp config, pass the paths explicitly:
`swiftlint lint --config /tmp/probe.yml Sources Tests`.

## Relax lint rules for tests with a nested config, not a global disable

`Tests/.swiftlint.yml` with `parent_config: ../.swiftlint.yml` inherits the root config and lets the
test target disable `force_unwrapping` on its own. Caveat: a child's `disabled_rules` replaces the
parent's list rather than appending, so restate the parent's entries.

## Set lint `error:` thresholds above the current worst offender

CI fails only on `error`-severity violations. Picking thresholds from the measured baseline (rather
than aspirational values) means linting lands green and existing debt shows up as warnings you can
ratchet down, instead of a red pipeline everyone learns to ignore.

## Docs in this repo disagree; know the hierarchy

`CLAUDE.md` + `README.md` are current. `SESSION-STATUS.md` is an April 2026 snapshot (now
bannered), and `CueFlow-Engineering-Spec.md` is the pre-implementation spec — it still calls the app
"CueFlow" and predates the landmark-matching design entirely. Verify against code before trusting
either.
