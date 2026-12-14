#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -target arm64-apple-macos14.0 -module-cache-path build/cache -warnings-as-errors Sources/{Practice,Library,Judge}.swift Tests/Limits.swift -o build/limits
build/limits
swiftc -target arm64-apple-macos14.0 -module-cache-path build/cache -warnings-as-errors Sources/{Practice,Library}.swift Tests/StorageChecks.swift -o build/storage-checks
build/storage-checks
swiftc -target arm64-apple-macos14.0 -module-cache-path build/cache -warnings-as-errors Sources/{Practice,Library,Judge}.swift Tests/Checks.swift -o build/checks
build/checks
swiftc -target arm64-apple-macos14.0 -module-cache-path build/cache -warnings-as-errors Sources/{Practice,Library,Judge,Session}.swift Tests/SessionChecks.swift -o build/session-checks
build/session-checks
