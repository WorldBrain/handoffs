#!/usr/bin/env bash

set -euo pipefail

usage() {
    echo "Usage: $0 PATH_TO_SIGNED_PKG" >&2
}

if [[ $# -ne 1 || ! -f "$1" ]]; then
    usage
    exit 64
fi

for variable_name in APPLE_NOTARY_KEY_BASE64 APPLE_NOTARY_KEY_ID APPLE_NOTARY_ISSUER_ID; do
    if [[ -z "${!variable_name:-}" ]]; then
        echo "Missing required environment variable: $variable_name" >&2
        exit 78
    fi
done

package_path="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
temporary_directory="$(mktemp -d)"
notary_key_path="$temporary_directory/AuthKey_${APPLE_NOTARY_KEY_ID}.p8"
submission_result="$temporary_directory/notary-result.json"
notary_log="${package_path%.pkg}.notary-log.json"
trap 'rm -rf "$temporary_directory"' EXIT

printf '%s' "$APPLE_NOTARY_KEY_BASE64" | base64 --decode > "$notary_key_path"
chmod 0600 "$notary_key_path"

if ! xcrun notarytool submit "$package_path" \
    --key "$notary_key_path" \
    --key-id "$APPLE_NOTARY_KEY_ID" \
    --issuer "$APPLE_NOTARY_ISSUER_ID" \
    --wait \
    --output-format json > "$submission_result"; then
    cp "$submission_result" "${package_path%.pkg}.notary-result.json"
    echo "Notary submission failed; the response was preserved beside the package." >&2
    exit 1
fi

submission_id="$(plutil -extract id raw -o - "$submission_result")"
submission_status="$(plutil -extract status raw -o - "$submission_result")"

xcrun notarytool log "$submission_id" \
    --key "$notary_key_path" \
    --key-id "$APPLE_NOTARY_KEY_ID" \
    --issuer "$APPLE_NOTARY_ISSUER_ID" \
    "$notary_log"

if [[ "$submission_status" != "Accepted" ]]; then
    cp "$submission_result" "${package_path%.pkg}.notary-result.json"
    echo "Notary service returned status: $submission_status" >&2
    exit 1
fi

xcrun stapler staple "$package_path"
xcrun stapler validate "$package_path"

echo "Notarization accepted and ticket stapled: $submission_id"
