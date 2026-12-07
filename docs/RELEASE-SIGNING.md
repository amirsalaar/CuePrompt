# Release signing and notarization

Releases are signed with a **Developer ID Application** certificate and notarized
by Apple. Without that, Gatekeeper blocks the download and users have to run
`sudo xattr -cr /Applications/CuePrompt.app` — which is exactly what releases up
to `v0.1.6` required.

`.github/workflows/release.yml` **fails closed**: if any of the five secrets below
is missing, the job stops before tagging or publishing. It will not silently ship
an ad-hoc build.

| Secret | What it is |
| --- | --- |
| `DEVELOPER_ID_CERT_BASE64` | base64 of the `.p12` containing the cert **and its private key** |
| `DEVELOPER_ID_CERT_PASSWORD` | the password set when exporting that `.p12` |
| `APPLE_ID` | Apple ID used for notarization (`amirsalaar@gmail.com`) |
| `APPLE_ID_PASSWORD` | app-specific password for that Apple ID |
| `APPLE_TEAM_ID` | `95865DATRD` |
| `SPARKLE_ED_PRIVATE_KEY` | Ed25519 private seed used to sign the Sparkle appcast |

Account facts for this project:

- Team ID: `95865DATRD` (AMIRSALAR SOJOUDI)
- Certificate: `Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD)`, valid
  until **2028-01-04**
- Sparkle public key (`SUPublicEDKey`): `97ttVrA3qY1vzIpr9IHgq9K45fw/0+941eZBPRG2WWs=`

## One-time setup

### 1. App-specific password

<https://account.apple.com> → **Sign-In and Security** → **App-Specific Passwords**
→ **+**, name it `CuePrompt CI`. Copy the `xxxx-xxxx-xxxx-xxxx` value; Apple shows
it once. Your normal Apple ID password does not work for `notarytool`.

### 2. Get a `.p12` with the private key

A `.cer` downloaded from the developer portal is **only the public certificate**.
Signing needs the private key that was generated with the CSR, and the key never
leaves the keychain of the machine that made it. Two ways forward:

**A. The machine that already has the key** (the one that signed Whisp2 releases —
certificate created 2026-12-05). Keychain Access → **My Certificates** → expand
`Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD)` so the private key is
visible → right-click the certificate → **Export…** → `.p12` → set a password.
Confirm it worked: `security find-identity -v -p codesigning` lists the identity.

**B. Create a new certificate on this machine.** The private key is generated here,
so it can be exported immediately:

1. Keychain Access → **Certificate Assistant** → **Request a Certificate From a
   Certificate Authority…** → email `amirsalaar@gmail.com`, name `AMIRSALAR
   SOJOUDI`, **Saved to disk**, continue. Save `CertificateSigningRequest.certSigningRequest`.
2. <https://developer.apple.com/account/resources/certificates> → **+** →
   **Developer ID Application** → upload the CSR → download `developerID_application.cer`.
3. Double-click the `.cer`. It pairs with the private key already in the login
   keychain. `security find-identity -v -p codesigning` should now list
   `Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD)`.
4. Export as `.p12` per option A.

Apple caps how many active Developer ID certificates a team can hold. If the portal
refuses to issue another, revoke an unused one there first.

> Keep the `.p12` and its password in a password manager. Losing it means creating
> a new certificate.

### 3. Push the secrets

Run on the machine that has the `.p12`:

```bash
scripts/setup-ci-signing.sh \
  --p12 ~/Desktop/developer-id.p12 \
  --apple-id amirsalaar@gmail.com \
  --team-id 95865DATRD
```

The script validates the export (private key present, Developer ID cert, team ID
match), then sets all five secrets through `gh secret set`, piping values over
stdin so they stay out of `ps` and shell history.

### 4. Verify without publishing

```bash
gh workflow run release.yml --repo amirsalaar/CuePrompt -f dry_run=true
gh run watch --repo amirsalaar/CuePrompt
```

A dry run builds, signs, notarizes and staples, uploads the `.zip` and `.dmg` as
run artifacts, and creates **no tag and no release**. Expect in the log:

```
✅ Signing mode: notarized
✅ Developer ID certificate imported: Developer ID Application: AMIRSALAR SOJOUDI (95865DATRD)
✅ App notarized and stapled
✅ DMG notarized and stapled
```

Then check a downloaded artifact:

```bash
codesign -dvvv /Volumes/CuePrompt/CuePrompt.app 2>&1 | grep -E "Authority|TeamIdentifier"
xcrun stapler validate /Volumes/CuePrompt/CuePrompt.app
xcrun stapler validate ~/Downloads/CuePrompt-<version>.dmg
spctl --assess --type execute --verbose=2 /Volumes/CuePrompt/CuePrompt.app
# expected: source=Notarized Developer ID
```

## What CI does

1. Resolves signing mode from the secrets. Missing → hard failure (unless a manual
   `allow_unsigned` run asked for an ad-hoc test build, which is never published).
2. Builds and tests, then assembles the bundle and icon.
3. Imports the `.p12` into a throwaway keychain in `$RUNNER_TEMP`, extracts the
   identity name, deletes the `.p12` file, and deletes the keychain in an
   `always()` cleanup step.
4. Signs inside-out (`dylib`/`framework`/`xpc` first, then the bundle) with hardened
   runtime, the `Entitlements/CuePrompt.entitlements` file, and a secure timestamp.
5. Notarizes the app (`notarytool submit --wait`), asserts `status: Accepted`,
   staples the ticket, then verifies with `codesign --verify --deep --strict`,
   `stapler validate`, and `spctl --assess`.
6. Builds the DMG, notarizes and staples it too, so the download itself is trusted.
7. Tags `v$VERSION` and publishes the stapled `.zip` + `.dmg`.

## Sparkle update signing

The updater trusts one Ed25519 key pair:

- public key lives in `SUPublicEDKey` in all three Info.plist locations
  (`scripts/build.sh`, `.github/workflows/release.yml`, root `Info.plist`)
- private key lives in the `SPARKLE_ED_PRIVATE_KEY` secret, in the login keychain
  item **Private key for signing Sparkle updates**, and in your password manager

Every release runs Sparkle's `generate_appcast`, which rewrites `appcast.xml` and
signs each enclosure. The feed is uploaded as a release asset, so
`https://github.com/amirsalaar/CuePrompt/releases/latest/download/appcast.xml`
always serves the newest one. Never hand-edit the appcast: regenerating rewrites
the signatures.

Export and restore the key with the Sparkle tools:

```bash
# export (from the keychain) and push to the repo secret
generate_keys -x /tmp/sparkle.key
gh secret set SPARKLE_ED_PRIVATE_KEY --repo amirsalaar/CuePrompt < /tmp/sparkle.key
shred -u /tmp/sparkle.key

# restore on another machine
generate_keys -f /path/to/exported.key
```

**Losing the private key is unrecoverable.** Every existing install pins the
current public key, so a new key cannot sign their updates. Recovering means a
manual reinstall for every user.

Rotating the key: Sparkle 2.10 supports a single `SUPublicEDKey`. Generate a new
pair, ship one release whose appcast is still signed with the **old** key but
whose app embeds the **new** public key, then switch the secret and public key for
the release after that.

## Rotating the certificate

The current certificate expires **2028-01-04**. Create a new Developer ID
Application cert, export the `.p12`, re-run `scripts/setup-ci-signing.sh`, then
run a dry run before the next real release. Revoking the old cert does not affect
already-notarized builds.

## Troubleshooting

- `status: Invalid` — read the log for the submission ID:
  `xcrun notarytool log <id> --apple-id <email> --team-id 95865DATRD --password <app-specific>`
- `No Developer ID Application identity in the imported .p12` — the `.p12` was
  exported without its private key (portal `.cer` only, or exported from the
  **Certificates** tab instead of **My Certificates**).
- `security import` fails — wrong `DEVELOPER_ID_CERT_PASSWORD`.
- `notarytool` rejects the credentials — app-specific password, not the Apple ID
  password; regenerate it if it was revoked.
