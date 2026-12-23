#!/bin/sh
# Build the ipk and install it on a router.
# Usage: scripts/deploy.sh [--reinstall] [user@host]   (default root@192.168.1.1)
set -eu

cd "$(dirname "$0")/.."

REINSTALL=
if [ "${1:-}" = "--reinstall" ]; then
	REINSTALL=--force-reinstall
	shift
fi
TARGET=${1:-root@192.168.1.1}

IPK=$(scripts/build-ipk.sh)
NAME=$(basename "$IPK")

scp -O "$IPK" "$TARGET:/tmp/$NAME" 2>/dev/null || scp "$IPK" "$TARGET:/tmp/$NAME"
# shellcheck disable=SC2029
ssh "$TARGET" "opkg install $REINSTALL /tmp/$NAME && rm -f /tmp/$NAME"
