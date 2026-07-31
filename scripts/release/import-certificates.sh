#!/usr/bin/env bash

set -euo pipefail

required_variables=(
    APPLE_APPLICATION_CERTIFICATE_BASE64
    APPLE_APPLICATION_CERTIFICATE_PASSWORD
    APPLE_INSTALLER_CERTIFICATE_BASE64
    APPLE_INSTALLER_CERTIFICATE_PASSWORD
    APPLE_APPLICATION_SIGNING_IDENTITY
    APPLE_INSTALLER_SIGNING_IDENTITY
    SIGNING_KEYCHAIN_PASSWORD
    SIGNING_KEYCHAIN_PATH
)

for variable_name in "${required_variables[@]}"; do
    if [[ -z "${!variable_name:-}" ]]; then
        echo "Missing required environment variable: $variable_name" >&2
        exit 78
    fi
done

temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT

application_certificate="$temporary_directory/developer-id-application.p12"
installer_certificate="$temporary_directory/developer-id-installer.p12"

printf '%s' "$APPLE_APPLICATION_CERTIFICATE_BASE64" | base64 --decode > "$application_certificate"
printf '%s' "$APPLE_INSTALLER_CERTIFICATE_BASE64" | base64 --decode > "$installer_certificate"
chmod 0600 "$application_certificate" "$installer_certificate"

security create-keychain -p "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN_PATH"
security set-keychain-settings -lut 21600 "$SIGNING_KEYCHAIN_PATH"
security unlock-keychain -p "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN_PATH"
security import "$application_certificate" \
    -k "$SIGNING_KEYCHAIN_PATH" \
    -P "$APPLE_APPLICATION_CERTIFICATE_PASSWORD" \
    -T /usr/bin/codesign \
    -T /usr/bin/security
security import "$installer_certificate" \
    -k "$SIGNING_KEYCHAIN_PATH" \
    -P "$APPLE_INSTALLER_CERTIFICATE_PASSWORD" \
    -T /usr/bin/productbuild \
    -T /usr/bin/productsign \
    -T /usr/bin/security
security set-key-partition-list \
    -S apple-tool:,apple: \
    -s \
    -k "$SIGNING_KEYCHAIN_PASSWORD" \
    "$SIGNING_KEYCHAIN_PATH"
security list-keychains -d user -s "$SIGNING_KEYCHAIN_PATH"

security find-identity -v -p codesigning "$SIGNING_KEYCHAIN_PATH" | grep -F "$APPLE_APPLICATION_SIGNING_IDENTITY" >/dev/null
security find-certificate -a -c "Developer ID Installer" "$SIGNING_KEYCHAIN_PATH" >/dev/null

echo "Developer ID certificates imported into the temporary release keychain."
