#!/usr/bin/env bash

set -euo pipefail

usage() {
    echo "Usage: $0 --version vX.Y.Z [--output-dir PATH]" >&2
}

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
release_version=""
output_dir="$repository_root/dist/build"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version)
            release_version="${2:-}"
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

build_root="${HANDOFFS_BUILD_ROOT:-$repository_root/.build/release-universal}"
products=(handoffs handoffsd)
architectures=(arm64 x86_64)

rm -rf "$output_dir"
mkdir -p "$output_dir"

for architecture in "${architectures[@]}"; do
    architecture_build_root="$build_root/$architecture"

    for product in "${products[@]}"; do
        MACOSX_DEPLOYMENT_TARGET=13.0 swift build \
            --package-path "$repository_root" \
            --build-path "$architecture_build_root" \
            --configuration release \
            --arch "$architecture" \
            --product "$product"
    done
done

for product in "${products[@]}"; do
    architecture_binaries=()

    for architecture in "${architectures[@]}"; do
        architecture_build_root="$build_root/$architecture"
        binary_dir="$(MACOSX_DEPLOYMENT_TARGET=13.0 swift build \
            --package-path "$repository_root" \
            --build-path "$architecture_build_root" \
            --configuration release \
            --arch "$architecture" \
            --show-bin-path)"
        architecture_binaries+=("$binary_dir/$product")
    done

    xcrun lipo -create "${architecture_binaries[@]}" -output "$output_dir/$product"
    chmod 0755 "$output_dir/$product"
    xcrun lipo "$output_dir/$product" -verify_arch arm64 x86_64
done

printf '%s\n' "$release_version" > "$output_dir/VERSION"
cp "$repository_root/LICENSE" "$output_dir/LICENSE"

echo "Universal release binaries are staged in $output_dir"
