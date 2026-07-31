# macOS signing and notarization

Handoffs releases are built as universal `arm64`/`x86_64` Swift executables, signed with the hardened runtime, placed in a signed installer package, submitted with `notarytool`, stapled, assessed by Gatekeeper, checksummed, described by an SPDX SBOM, and covered by GitHub artifact attestations.

The release workflow is [`release-macos.yml`](../.github/workflows/release-macos.yml). It runs only in the protected `macos-release` GitHub environment and accepts an existing tag matching `vX.Y.Z`.

## Apple prerequisites

The WorldBrain Apple Developer team must provide:

1. A **Developer ID Application** certificate and private key exported as a password-protected `.p12`.
2. A **Developer ID Installer** certificate and private key exported as a separate password-protected `.p12`.
3. An App Store Connect API key authorized to submit software to Apple's notary service, supplied as its `.p8` file, key ID, and issuer ID.

Do not commit any of these files. Certificates and the API key are imported into an ephemeral keychain on the GitHub-hosted runner and deleted in an `always()` cleanup step.

## GitHub environment configuration

Create an environment named `macos-release`, restrict it to tags matching `v*`, and add a required reviewer before adding credentials. Configure these environment values:

| Kind | Name | Value |
| --- | --- | --- |
| Variable | `APPLE_APPLICATION_SIGNING_IDENTITY` | `Developer ID Application: WorldBrain UG (haftungsbeschränkt) (5YUPQC9D96)` |
| Variable | `APPLE_INSTALLER_SIGNING_IDENTITY` | `Developer ID Installer: WorldBrain UG (haftungsbeschränkt) (5YUPQC9D96)` |
| Variable | `APPLE_NOTARY_KEY_ID` | App Store Connect API key ID |
| Variable | `APPLE_NOTARY_ISSUER_ID` | App Store Connect issuer UUID |
| Variable | `MACOS_RELEASES_ENABLED` | Keep `false` until U0 is complete and all credentials are configured; set to `true` to permit releases |
| Secret | `APPLE_APPLICATION_CERTIFICATE_BASE64` | Base64-encoded application `.p12` |
| Secret | `APPLE_APPLICATION_CERTIFICATE_PASSWORD` | Password for the application `.p12` |
| Secret | `APPLE_INSTALLER_CERTIFICATE_BASE64` | Base64-encoded installer `.p12` |
| Secret | `APPLE_INSTALLER_CERTIFICATE_PASSWORD` | Password for the installer `.p12` |
| Secret | `APPLE_NOTARY_KEY_BASE64` | Base64-encoded App Store Connect `.p8` |

Encode each credential without copying it into the shell history:

```bash
base64 -i DeveloperIDApplication.p12 | pbcopy
base64 -i DeveloperIDInstaller.p12 | pbcopy
base64 -i AuthKey_KEYID.p8 | pbcopy
```

Paste the clipboard contents into the corresponding GitHub environment secret. GitHub must never receive local Keychain exports except through these encrypted secret fields.

## Release flow

1. Confirm `main` is green and the version follows semantic versioning.
2. Create and push a signed or annotated `vX.Y.Z` tag.
3. Approve the `macos-release` deployment when GitHub requests it.
4. Inspect the uploaded notary log even when Apple returns `Accepted`.
5. Download the package and verify it on a clean supported Mac before announcing the release.

The workflow can be retried manually for an existing tag until a release has been published. It never creates a tag, chooses a release commit, or replaces assets on an existing immutable release. The repository starts with `MACOS_RELEASES_ENABLED=false` so the pre-alpha scaffold cannot accidentally become a public installer.

## Local verification

After downloading a release:

```bash
shasum -a 256 -c Handoffs-vX.Y.Z.pkg.sha256
pkgutil --check-signature Handoffs-vX.Y.Z.pkg
xcrun stapler validate Handoffs-vX.Y.Z.pkg
spctl --assess --type install --verbose=4 Handoffs-vX.Y.Z.pkg
gh attestation verify Handoffs-vX.Y.Z.pkg --repo WorldBrain/handoffs
gh attestation verify Handoffs-vX.Y.Z.pkg \
  --repo WorldBrain/handoffs \
  --predicate-type https://spdx.dev/Document/v2.3
```

## Local notarization

For a local release rehearsal, export the same environment variables documented above, import the certificates into a temporary keychain with `scripts/release/import-certificates.sh`, then run:

```bash
scripts/release/build-macos.sh --version vX.Y.Z
scripts/release/package-macos.sh \
  --version vX.Y.Z \
  --input-dir dist/build \
  --output-dir dist/release
scripts/release/notarize-macos.sh dist/release/Handoffs-vX.Y.Z.pkg
scripts/release/verify-macos.sh dist/release/Handoffs-vX.Y.Z.pkg
scripts/release/cleanup-keychain.sh
```

Once U0 and the product implementation are complete, Apple credentials are the only external secret prerequisite. The repository already contains the build, signing, packaging, notarization, stapling, verification, SBOM, provenance, and publishing logic.
