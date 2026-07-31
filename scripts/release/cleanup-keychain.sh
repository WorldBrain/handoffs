#!/usr/bin/env bash

set -euo pipefail

if [[ -n "${SIGNING_KEYCHAIN_PATH:-}" && -f "$SIGNING_KEYCHAIN_PATH" ]]; then
    security delete-keychain "$SIGNING_KEYCHAIN_PATH"
fi
