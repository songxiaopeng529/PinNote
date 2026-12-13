#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
swiftc -parse-as-library "$root/Sources/Models.swift" "$root/Tests/StorageRegression.swift" \
    -o "$scratch/pinnote-tests"
"$scratch/pinnote-tests"
