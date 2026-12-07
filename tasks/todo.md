# Todo

## 2026-12-06 — Sparkle auto-update (branch `feature/sparkle-updater`)

- [x] Sparkle 2.10.1 as an SPM binary dependency; `UpdateController` wraps
      `SPUStandardUpdaterController`, started from the first window's `onAppear` (Sparkle
      refuses to start before the app finishes launching).
- [x] Entry points: app menu "Check for Updates…", menu-bar item, and a new Settings → General
      tab with the version, the auto-check toggle, and the manual check.
- [x] Info.plist keys in all three locations: `SUFeedURL`, `SUPublicEDKey`,
      `SUEnableAutomaticChecks`, `SUScheduledCheckInterval` (24h), `SUAllowsAutomaticUpdates=false`
      so it prompts instead of installing silently.
- [x] Feed is a release asset: `generate_appcast` signs each enclosure, the workflow uploads
      `appcast.xml`, and `releases/latest/download/appcast.xml` is the stable `SUFeedURL`.
- [x] `SPARKLE_ED_PRIVATE_KEY` secret set; the key is also in the login keychain and in
      `~/Desktop/cueprompt-sparkle-ed25519.key` for the user to move into a password manager.
- [x] Signing: `build.sh` and the workflow embed `Sparkle.framework`, add the
      `@executable_path/../Frameworks` rpath, and re-sign `Autoupdate`, `Updater.app` and both
      XPC services deepest-first with `--preserve-metadata=identifier,entitlements` before the
      framework and the app. The old generic `find` loop is gone.
- [x] Local end-to-end proof: served a signed appcast over `127.0.0.1`, launched a 0.1.6 build
      pointed at it, and Sparkle downloaded 0.2.0, verified the EdDSA signature, ran
      `Autoupdate`, replaced the bundle and relaunched it (bundle now reports 0.2.0).
- [x] CI dry run `47753098817` green (0.1.9 build, not published). Artifacts checked locally:
      `Sparkle.framework` embedded, `@executable_path/../Frameworks` rpath present,
      `Autoupdate`/`Updater.app`/`Installer.xpc`/framework all signed by
      `Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD)`, app stapled and
      `spctl` = `accepted, source=Notarized Developer ID`, `appcast.xml` carries
      `sparkle:edSignature` and the right `sparkle:version`/`shortVersionString`.
- [x] `paths-ignore` widened from `*.md` to `**/*.md`: the earlier value only matched
      root-level markdown, so the docs-only commit `a90aa88` cut an unintended **v0.1.8**
      (notarized, but without the updater).
- [x] **Shipped.** PR #7 merged; release run `47754993154` published **v0.1.9** with
      `CuePrompt-0.1.9.zip`, `CuePrompt-0.1.9.dmg` and `appcast.xml`. The published zip was
      re-checked: signature valid, `spctl` = `accepted, source=Notarized Developer ID`,
      stapled, `SUPublicEDKey`/`SUFeedURL` present, `Updater.app` signed by team `95865DATRD`.
      The live feed at `releases/latest/download/appcast.xml` serves version `019` / `0.1.9`
      with a valid `sparkle:edSignature`.
- [x] **Live update proven with real artifacts.** Installed the published notarized
      `CuePrompt-0.1.9.zip`, launched it, and Sparkle showed "CuePrompt 0.1.10 is now
      available—you have 0.1.9". Install Update downloaded from the live appcast, verified the
      EdDSA signature (`OK: EdDSA signature is correct for update`), installed, and relaunched:
      the bundle then reported `0.1.10` / `0110`.
- [x] `VERSION` bumped to `0.1.10` (PR #8) and released: run `47758915673`, assets
      `CuePrompt-0.1.10.zip`, `CuePrompt-0.1.10.dmg`, `appcast.xml`; live feed serves
      `sparkle:version 0110`.
- [x] `0.1.7` and `0.1.8` have no updater, so those installs need one manual update.
- [ ] Follow-up: Sparkle's prompt can appear while presenting. Consider suspending scheduled
      checks in `startPresenting()` and restoring them in `stopPresenting()`.
- [ ] Follow-up: `performSetup()` calls `appState.setup()` before `updateController.start()`.
      `setup()` touches `~/Documents/Models`, so the first-launch Documents permission prompt
      blocks Sparkle from starting until it is answered. Start the updater first.
- [ ] Next release auto-bumps to `0.1.11` (`VERSION` now matches the latest tag).

### Licensing / legal

- [ ] **Blocker: upstream has no license.** `jacobsurber/CuePrompt` contains no LICENSE and the
      fork is 21 commits ahead of it, with Jacob's original implementation still the bulk of
      `Sources/`. No license means all rights reserved, so publishing derivative binaries is
      unlicensed use, and the Developer Program License Agreement has you represent that you
      hold the rights to what you sign. His other repos (`Whisp`, `whisp2`) are MIT, so ask him
      to license this one too, or get written permission, or replace the code.
- [ ] Add a LICENSE to this repo once the above is resolved (MIT matches his other projects;
      Apache-2.0 adds an explicit patent grant).
- [ ] `THIRD-PARTY-NOTICES.md`: MIT (WhisperKit, yyjson, Sparkle) and Apache-2.0
      (swift-transformers, swift-jinja, swift-crypto, swift-asn1, swift-collections,
      swift-argument-parser). Apache-2.0 §4 also requires propagating `NOTICE.txt`
      (swift-crypto, swift-asn1 have one). Bundle the file in `Contents/Resources` and link it
      from the About/Settings UI and README.
- [ ] `PRIVACY.md`: audio processed on-device, no telemetry, WhisperKit model downloads from
      HuggingFace, extension notes over `ws://localhost:19876`, Google Slides content never
      leaves the machine. Required for a Chrome Web Store listing, recommended for the app.
- [ ] `ITSAppUsesNonExemptEncryption = false` in Info.plist (standard TLS only) and an EAR
      self-classification note.
- [ ] Ownership: individual Apple account means AMIRSALAR SOJOUDI is the developer of record and
      the name users see in Gatekeeper. If CuePrompt belongs to RentRadar Technologies Inc., use
      an organization account (D-U-N-S) or a written IP assignment.
- [ ] Trademark check for "CuePrompt" (several projects use the name) before investing in it.
- [ ] Chrome extension: `icons/` still missing (Chrome refuses to load it), plus privacy policy
      URL and permission justifications if it is ever published.

## 2026-12-06 — Notarized releases (branch `feature/notarized-releases`)

Every release through `v0.1.6` was ad-hoc signed: the repo had **zero** Actions secrets
(`gh secret list` empty), so `release.yml` fell back to `codesign --sign -` and skipped
notarization. Users had to run `sudo xattr -cr` from the release notes.

- [x] Rewrote the signing half of `release.yml` after the Whisp2 pipeline (which produced
the notarized `Whisp2-1.10.1`): throwaway keychain in `$RUNNER_TEMP`, identity extracted by
**name** not SHA-1, `.p12` deleted right after import, keychain deleted in an `always()`
step, hardened runtime + secure timestamp, inside-out signing instead of `--deep`.
- [x] **Fail closed.** Missing secrets now stop the job before any tag or publish instead of
shipping an ad-hoc build. `workflow_dispatch` takes `dry_run=true` (sign + notarize,
artifacts on the run, nothing published) and `allow_unsigned` (ad-hoc test build, never
published).
- [x] Two notarization submissions: app (so the `.zip` verifies offline) and DMG (so the
download itself is trusted). Both stapled, both checked with `stapler validate` and
`spctl --assess`. `notarytool` is asserted on `status: Accepted` because it can exit 0 on
`Invalid`.
- [x] `scripts/setup-ci-signing.sh` validates a `.p12` (private key present, Developer ID
cert, team ID match) and pushes the five secrets over stdin. `--dry-run` validates only.
- [x] `docs/RELEASE-SIGNING.md` covers app-specific password, both ways to obtain a `.p12`,
the secret table, dry-run verification, and cert rotation.
- [x] Release notes and README no longer tell users to clear quarantine.
- [x] `actionlint` + `shellcheck` clean; YAML parses.
- [x] Five secrets set on the repo; `gh secret list` confirms them.
- [x] **Found and fixed a pre-existing CI blocker while verifying:**
      `testSwapDuringAppendDoesNotDeallocateInFlightRequest` failed on every runner because
      SFSpeech keeps the request alive past the autorelease pool after `append`. Now polls with
      a 5s deadline; confirmed it still fails if the sink is made to retain. Local `swift test
      --parallel` passes (119 tests).
- [x] `.github/workflows/notarize-check.yml` was a temporary branch-only copy of the release
      pipeline (publish step removed) used to prove notarization before merging. Deleted again
      after the green run.

### End-to-end verification (run 47746486202, artifacts downloaded and re-checked locally)

```
codesign: Authority=Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD), flags=runtime, Timestamp set
stapler validate (app): The validate action worked!
stapler validate (dmg): The validate action worked!
spctl --type execute (app): accepted, source=Notarized Developer ID
spctl --type open   (dmg): accepted, source=Notarized Developer ID
```

Two runner-only problems surfaced on the way, both fixed in `release.yml`:

1. `swift build --arch arm64 --arch x86_64` exits **1** on SwiftPM 6.1.2 while writing a valid
   universal binary (probe: `build_rc=1`, `lipo -archs` = `x86_64 arm64`). The old `|| true`
   hid this; the step now captures the status, validates the product with `-f` + `lipo`, and
   reports the exit code as a warning. Note Actions runs steps with `bash -e`, so the status
   capture needs `set +e` around the build.
2. `spctl --assess --type open` on the DMG answered `source=no usable signature` until the
   image was signed. The DMG is now `codesign`ed before notarization.

The certificate private key was supplied as `~/Desktop/Certificates.p12`; the five repo
secrets are set (`gh secret list`). Certificate expires 2028-01-04.

### Shipped

PR #6 merged; release run `47750225297` published **v0.1.7** (not a prerelease). The published
DMG was downloaded and re-verified: signed, stapled, `spctl` accepted with `source=Notarized
Developer ID`, and the app inside it is stapled and accepted too. Release notes no longer
mention `xattr`.

### Open

`VERSION` still reads `0.1.6` while `v0.1.7` is published — the workflow auto-bumps but never
syncs the file back (Whisp2 syncs it to main in a `[skip ci]` commit). Harmless because the
bump loop skips existing tags, but the file now lags one release.

### Not done deliberately

`make build-notarize` still parses `--notarize` and does nothing (`scripts/build.sh`). Local
notarization is out of scope here; CI owns it. Either wire it to `notarytool` with a stored
keychain profile or delete the target so it stops lying.

## 2026-08-26 — SIGSEGV on the audio render thread (branch `fix/audio-tap-race`)

Crash report from v0.1.5: `EXC_BAD_ACCESS (SIGSEGV)`, `pc: 0x0`, faulting thread
`com.apple.audio.IOThread.client`. Process had been in `Background` role for 4h14m.

- [x] **Root cause: the input tap was re-installed on a running engine every session
      rotation.** `startRecognitionTask()` did `removeTap` + `installTap` with a block that
      captured that session's request, while the engine stayed started across rotations
      (≤55s session limit, or 8s silence watchdog). The crash report caught all three sides:
      thread 10 installing the new tap, thread 7 in `_Block_release` freeing the old block
      and its buffered `AVAudioBuffer`s, thread 6 (render) jumping to a null pointer.
- [x] Tap is now installed **once**, in `startListening()` before `engine.start()`; rotation
      retargets the new `SpeechAudioSink` instead. Removal happens only after `engine.stop()`.
- [x] Fixed a second bug in the same code: the old tap kept calling `append()` on a request
      that `stopRecognitionTask()` had already sent `endAudio()` to, for the 300ms gap.
- [x] 6 sink tests (119 total). Verified clean under `swift test --sanitize=thread`, and
      confirmed the race test has teeth by checking TSan reports a race with the lock removed.

### Not covered by tests

`AppleSpeechProvider` needs a microphone and a running `AVAudioEngine`, so the tap lifecycle
itself can't be unit tested — only the sink can. Needs a manual run: present, let it sit long
enough for several rotations (>1 min, plus silence to trip the 8s watchdog), confirm tracking
still works and it doesn't crash.

### Related, still open

The mic keeps running while paused (`togglePause` never calls `stopListening`), which is why
this app was rotating sessions for four hours in the background with nobody speaking. Fixing the
tap removes the crash; stopping the mic on pause would remove the exposure.

## 2026-08-19 — Crash/hang after finishing a speech (branch `fix/recovery-index-space`)

Reported: app crashes or stops responding after finishing a full speech, clicking pause, and
sitting in the background. Intermittent, hard to reproduce.

- [x] **Root cause (crash): recovery index built in the wrong index space.** `LandmarkIndex` came
      from `TextNormalizer.normalizeText(text)` (fillers dropped, numbers expanded) while
      `cursorPosition` walks `displayWords`. `attemptRecovery` built
      `cursorPosition..<index.wordCount` from both, which **traps** once the cursor passes the
      shorter count — i.e. at the end of a script, ~15s after the speaker stops, when the tick
      timer fires recovery. Reproduced deterministically, then fixed by indexing `matchWords`.
- [x] **Recovery ran while paused** — the 1s tick calls `attemptRecovery()` whenever `isLost` is
      set, with no pause guard, so it re-scanned the script every second and could jump the
      cursor under a stopped speaker. Added the guard; `resume()` now clears `isLost`.
- [x] **60fps interpolation timer never stopped** — scheduled in `updateNSView`, invalidated only
      in `deinit`. Now stopped while paused and in `dismantleNSView`.
- [x] **Provider teardown race** — `stopListening()` resolved `activeProvider` inside a detached
      Task, so stop-then-start (switchProvider) killed the new provider. Captured synchronously.
- [x] 15 new tests (113 total, was 98); lint and release build clean.

### Still open — needs a product decision

**The mic stays hot while paused.** `togglePause()` calls `engine.pause()` but never
`speechCoordinator.stopListening()`, so the audio engine keeps running and
`AppleSpeechProvider`'s watchdog keeps rotating recognition sessions every few seconds for as
long as the app sits paused in the background. The engine discards the words, so this is a
power/privacy cost, not a correctness bug.

Stopping the mic on pause is a one-line change in `togglePause()` (now safe, given the provider
teardown fix), but it trades instant resume for a ~200-500ms recognizer restart and would need a
real-mic test. Left for the user to choose.

## 2026-08-17 — Linting, README, doc reconciliation (branch `chore/lint-and-docs`)

Follow-on from `/init`, which refreshed `CLAUDE.md`.

- [x] **CLAUDE.md corrections** — added a CI & Releasing section (pushing non-`.md` to `main` cuts a
      release), documented that bundle `Info.plist` is generated in two places and the root one is
      dead, explained why `make setup-local-signing` matters, replaced the stale 30-line file tree
      with a compact map, added `--filter` / `Tests/Fixtures` notes, and repointed the landmark
      reference at the source files (the spec never mentions landmarks).
- [x] **SwiftLint setup** — `.swiftlint.yml` opts into the rules CLAUDE.md asserts
      (`force_unwrapping`, `function_body_length: 40`); `Tests/.swiftlint.yml` relaxes
      `force_unwrapping` for XCTest fixtures via `parent_config`. Thresholds chosen so the current
      baseline has **0 error-severity** violations, so CI is green from day one.
- [x] **Autocorrected mechanical violations** — `swiftlint --fix` touched 9 files (brace placement,
      `_` for unused closure params, redundant `= nil`). Verified: `swift build` clean,
      98 XCTest cases pass.
- [x] **CI + Makefile** — added a `lint` job to `.github/workflows/ci.yml`, plus `make lint` and
      `make lint-fix`.
- [x] **README.md** — written from scratch: install, build, speech providers, extension loading,
      dev loop, repo map, release behavior.
- [x] **SESSION-STATUS.md reconciled** — banner marking it a historical snapshot, BUG 1 marked
      fixed with the actual implementation, corrected the hardcoded `/Users/jacobsurber/...` path
      and the wrong debug binary path.

### Known debt left deliberately (warnings, not errors)

| Rule | Count | Note |
| --- | --- | --- |
| `force_unwrapping` | 15 | all in `Sources/`; CLAUDE.md forbids these, so they're real drift |
| `non_optional_string_data_conversion` | 11 | `str.data(using:.utf8)!` → `Data(str.utf8)`; not autocorrectable |
| `function_body_length` | 4 | worst: `PrompterTextView.makeNSView` at 128 lines |
| `cyclomatic_complexity` | 4 | worst: `FuzzyMatcher` and `WhisperKitProvider.start` at 14 |

Ratchet plan: fix a category, then lower the matching `error:` threshold in `.swiftlint.yml`.

### Open defects found but not fixed (need a decision)

1. **`Extension/icons/` is missing** while `manifest.json` declares `icon16/48/128.png` — Chrome
   refuses to load the unpacked extension. Either add the icons or drop the `icons` /
   `action.default_icon` keys.
2. **`AppSettings.preferredProvider` has two different defaults** — the property initializer says
   `"Apple Speech"`, but `init(from:)`'s `decodeIfPresent` fallback says `"WhisperKit"`. A fresh
   install and a settings blob missing that key disagree.
