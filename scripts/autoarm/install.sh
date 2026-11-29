#!/bin/sh
# Bluefield: installs or removes the LaunchDaemon that arms the AMDHV kext at boot (run with sudo).

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
LIBEXEC=/usr/local/libexec/amd-vt-mac
LABEL=com.bluefield.amd-vt-mac.arm
PLIST=/Library/LaunchDaemons/$LABEL.plist

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }

if [ "${1:-}" = "--uninstall" ]; then
    launchctl bootout system "$PLIST" 2>/dev/null || true
    rm -f "$PLIST"
    rm -rf "$LIBEXEC" /var/db/amd-vt-mac
    echo "removed; the kext stays inert from the next boot"
    exit 0
fi

[ -x "$REPO/build/amd-info" ] || { echo "build the tools first: make tools" >&2; exit 1; }

mkdir -p "$LIBEXEC"
install -m 755 -o root -g wheel "$REPO/build/amd-info" "$LIBEXEC/amd-info"
install -m 755 -o root -g wheel "$HERE/arm-at-boot.sh" "$LIBEXEC/arm-at-boot.sh"
install -m 644 -o root -g wheel "$HERE/$LABEL.plist" "$PLIST"
plutil -lint "$PLIST"

launchctl bootout system "$PLIST" 2>/dev/null || true
launchctl bootstrap system "$PLIST"
echo "installed: arms at every boot, log in /var/log/amd-vt-mac-arm.log"
