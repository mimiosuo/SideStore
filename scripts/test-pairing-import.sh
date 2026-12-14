#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
common=Dependencies/minimuxer/Common
swiftc -parse-as-library -swift-version 5 -emit-module -emit-object -whole-module-optimization -module-name MinimuxerCommon \
  -emit-module-path "$tmp/MinimuxerCommon.swiftmodule" -o "$tmp/Common.o" \
  "$common/PairingProtocol.swift" "$common/MinimuxerConstants.swift" "$common/ConcurrencyUtils.swift" "$common/PairingFile.swift"
swiftc -parse-as-library -swift-version 5 -I "$tmp" -o "$tmp/regression" "$tmp/Common.o" \
  SideStore/Core/Pairing/PairingFileManager.swift scripts/PairingImportRegression.swift
"$tmp/regression"
