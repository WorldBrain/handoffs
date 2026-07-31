#!/usr/bin/env bash

set -euo pipefail

usage() {
    echo "Usage: $0 --version vX.Y.Z --input-dir PATH [--output-dir PATH]" >&2
}

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
release_version=""
input_dir=""
output_dir="$repository_root/dist/release"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            release_version="${2:-}"
            shift 2
            ;;
        --input-dir)
            input_dir="${2:-}"
            shift 2
            ;;
        --output-dir)
            output_dir="${2:-}"
            shift 2
            ;;
        *)
            usage
            exit 64
            ;;
    esac
done

if [[ ! "$release_version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]]; then
    echo "Release version must be a tag such as v1.2.3." >&2
    exit 64
fi

if [[ -z "$input_dir" || ! -x "$input_dir/handoffs" || ! -x "$input_dir/handoffsd" ]]; then
    echo "The input directory must contain executable handoffs and handoffsd binaries." >&2
    exit 66
fi

for variable_name in APPLE_APPLICATION_SIGNING_IDENTITY APPLE_INSTALLER_SIGNING_IDENTITY; do
    if [[ -z "${!variable_name:-}" ]]; then
        echo "Missing required environment variable: $variable_name" >&2
        exit 78
    fi
done

package_version="${release_version#v}"
temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT

package_root="$temporary_directory/root"
installation_root="$package_root/Library/Application Support/WorldBrain/Handoffs"
component_package="$temporary_directory/Handoffs-component.pkg"
final_package="$output_dir/Handoffs-$release_version.pkg"

mkdir -p "$installation_root/bin" "$package_root/Library/LaunchAgents" "$package_root/usr/local/bin" "$output_dir"
install -m 0755 "$input_dir/handoffs" "$installation_root/bin/handoffs"
install -m 0755 "$input_dir/handoffsd" "$installation_root/bin/handoffsd"
install -m 0644 "$repository_root/packaging/io.worldbrain.handoffs.plist" \
    "$package_root/Library/LaunchAgents/io.worldbrain.handoffs.plist"
ln -s "/Library/Application Support/WorldBrain/Handoffs/bin/handoffs" \
    "$package_root/usr/local/bin/handoffs"

codesign_arguments=(--force --options runtime --timestamp --sign "$APPLE_APPLICATION_SIGNING_IDENTITY")
productbuild_arguments=(--sign "$APPLE_INSTALLER_SIGNING_IDENTITY" --timestamp)

if [[ -n "${SIGNING_KEYCHAIN_PATH:-}" ]]; then
    codesign_arguments+=(--keychain "$SIGNING_KEYCHAIN_PATH")
    productbuild_arguments+=(--keychain "$SIGNING_KEYCHAIN_PATH")
fi

for executable_path in "$installation_root/bin/handoffs" "$installation_root/bin/handoffsd"; do
    codesign "${codesign_arguments[@]}" "$executable_path"
    codesign --verify --strict --verbose=2 "$executable_path"

    if codesign -d --entitlements :- "$executable_path" 2>/dev/null | grep -q 'com.apple.security.get-task-allow'; then
        echo "Forbidden get-task-allow entitlement found in $executable_path" >&2
        exit 65
    fi
done

plutil -lint "$package_root/Library/LaunchAgents/io.worldbrain.handoffs.plist"
pkgbuild \
    --root "$package_root" \
    --identifier io.worldbrain.handoffs \
    --version "$package_version" \
    --install-location / \
    --ownership recommended \
    "$component_package"
productbuild \
    "${productbuild_arguments[@]}" \
    --package "$component_package" \
    "$final_package"

pkgutil --check-signature "$final_package"
echo "Signed installer package created at $final_package"
