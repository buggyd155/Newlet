#!/bin/bash
# 使用 CLT 与系统 Python 执行本地测试。
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

xcrun swiftc -swift-version 5 -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos13.0" \
  -module-cache-path "$WORK/modules" -module-name NewletTests \
  Tests/*.swift Sources/Shared/CreationRequest.swift Sources/Shared/Templates.swift Sources/Shared/FinderPathCopy.swift \
  Sources/FinderMenu/TemplateCopy.swift Sources/FinderMenu/TemplateLibrary.swift \
  -o "$WORK/tests"
"$WORK/tests"
python3 Tests/office_packages.py

python3 Tests/install_storage.py
