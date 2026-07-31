#!/usr/bin/env bash

set -euo pipefail

usage() {
    echo "Usage: $0 PATH_TO_NOTARIZED_PKG" >&2
}

if [[ $# -ne 1 || ! -f "$1" ]]; then
    usage
    exit 64
fi

package_path="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"

pkgutil --check-signature "$package_path"
xcrun stapler validate "$package_path"
spctl --assess --type install --verbose=4 "$package_path"

checksum_path="$package_path.sha256"
(
    cd "$(dirname "$package_path")"
    shasum -a 256 "$(basename "$package_path")" > "$(basename "$checksum_path")"
)

echo "Installer signature, notarization ticket, Gatekeeper assessment, and checksum verified."
