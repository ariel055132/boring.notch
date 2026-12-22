#!/bin/bash
set -euo pipefail

# Build the Debug configuration first; this links the app's actual module and dylib.
services_products_dir="${1:?Usage: scripts/check-background-services.sh <DerivedData/Build/Products/Debug>}"
services_repo_root="$(cd "$(dirname "$0")/.." && pwd)"
services_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/boring-notch-services-checks.XXXXXX")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
services_app_dir="$services_products_dir/Boring Notch.app"

xcrun swiftc -swift-version 6 -strict-concurrency=complete -warnings-as-errors \
  -parse-as-library -target "$(uname -m)-apple-macos14.0" \
  -module-cache-path "$services_build_dir/module-cache" \
  -I "$services_products_dir" -F "$services_products_dir" \
  "$services_repo_root/Tests/BackgroundServicesChecks.swift" \
  "$services_app_dir/Contents/MacOS/Boring Notch.debug.dylib" \
  -Xlinker -rpath -Xlinker "$services_app_dir/Contents/MacOS" \
  -Xlinker -rpath -Xlinker "$services_app_dir/Contents/Frameworks" \
  -o "$services_build_dir/background-services-checks"
"$services_build_dir/background-services-checks"
