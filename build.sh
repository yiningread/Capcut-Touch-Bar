#!/bin/zsh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "需要 Xcode Command Line Tools：xcode-select --install"
  exit 1
fi

ARCH="$(uname -m)"
clang++ -dynamiclib \
  -arch "$ARCH" \
  -fobjc-arc \
  -std=c++17 \
  -stdlib=libc++ \
  -mmacosx-version-min=11.0 \
  -framework AppKit \
  -framework Carbon \
  -o JYTouchBarInject.dylib \
  src/JYTouchBarInject.mm

codesign --force -s - JYTouchBarInject.dylib 2>/dev/null || true
echo "built: $ROOT/JYTouchBarInject.dylib"
file JYTouchBarInject.dylib
