#!/bin/bash
# Build the tiny setuid-root ACPI fan helper (x86_64 G614JV mainboard).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/build"
if [ "${UNIVERSAL:-0}" = "1" ]; then
    clang -O2 -Wall -Wextra -arch x86_64 -arch arm64 -o "$ROOT/build/armouryfan" "$ROOT/Sources/FanHelper/main.c" \
        -framework IOKit -framework CoreFoundation
else
    clang -O2 -Wall -Wextra -o "$ROOT/build/armouryfan" "$ROOT/Sources/FanHelper/main.c" \
        -framework IOKit -framework CoreFoundation
fi
codesign --force --sign - --timestamp=none "$ROOT/build/armouryfan" >/dev/null
echo "$ROOT/build/armouryfan"
