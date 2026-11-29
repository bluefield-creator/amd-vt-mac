#!/bin/sh
# Bluefield: arms the AMDHV kext once per boot, skipping if the previous attempt never finished.

set -u

TOOL=/usr/local/libexec/amd-vt-mac/amd-info
STATE_DIR=/var/db/amd-vt-mac
UNFINISHED_ARM="$STATE_DIR/arm-in-progress"

if [ -e "$UNFINISHED_ARM" ]; then
    echo "$(date): the previous arm never finished (panic?), staying inert; remove $UNFINISHED_ARM to re-enable"
    exit 1
fi

for _ in 1 2 3 4 5 6 7 8 9 10; do
    "$TOOL" info >/dev/null 2>&1 && break
    sleep 3
done

mkdir -p "$STATE_DIR"
touch "$UNFINISHED_ARM"
sync

if "$TOOL" arm; then
    rm -f "$UNFINISHED_ARM"
    echo "$(date): armed"
else
    rm -f "$UNFINISHED_ARM"
    echo "$(date): arm refused by the kext, staying inert"
    exit 1
fi
