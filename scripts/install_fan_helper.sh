#!/bin/bash
# Build and install the setuid-root ACPI fan helper for the G614JV.
# One administrator password is requested; no kext, reboot, or background service.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/build_fan_helper.sh" >/dev/null

if [ "$(id -u)" = "0" ]; then
    install -d -o root -g wheel -m 755 /usr/local/libexec
    install -o root -g wheel -m 4755 "$ROOT/build/armouryfan" /usr/local/libexec/armouryfan
else
    sudo install -d -o root -g wheel -m 755 /usr/local/libexec
    sudo install -o root -g wheel -m 4755 "$ROOT/build/armouryfan" /usr/local/libexec/armouryfan
fi
echo "Installed /usr/local/libexec/armouryfan (setuid root)."
