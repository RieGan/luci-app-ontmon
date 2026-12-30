#!/bin/sh
# Static checks and unit tests. Run from anywhere.
set -eu

cd "$(dirname "$0")/.."
PKG=luci-app-ontmon

# 24.10 has the stricter ucode parser of the supported releases
UCODE_IMAGE=docker.io/openwrt/rootfs:x86_64-24.10.8
if command -v ucode >/dev/null 2>&1; then
	UCODE=ucode
elif command -v podman >/dev/null 2>&1; then
	UCODE="podman run --rm -v $PWD:$PWD:Z -w $PWD $UCODE_IMAGE ucode"
elif command -v docker >/dev/null 2>&1; then
	UCODE="docker run --rm -v $PWD:$PWD:Z -w $PWD $UCODE_IMAGE ucode"
else
	echo "ucode not found (install it, podman or docker)" >&2
	exit 1
fi
# Must be absolute: ucode resolves relative paths against the importing file
UCODE_LIB=$PWD/$PKG/root/usr/share/ucode

echo "== ucode unit tests"
$UCODE -L "$UCODE_LIB" tests/run.uc

echo "== ucode syntax (daemon)"
# log and socket are not in the image, so leave them unresolved
$UCODE -cdynlink=log,dynlink=socket -L "$UCODE_LIB" \
	-o /dev/null "$PKG/root/usr/sbin/ontmon"

echo "== js syntax"
# LuCI views use a top-level `return`, so wrap each file in a function body.
find "$PKG/htdocs" -name '*.js' -print0 | xargs -0 node -e '
for (const f of process.argv.slice(1)) {
	try { new Function(require("fs").readFileSync(f, "utf8")); }
	catch (e) { console.error(f + ": " + e.message); process.exitCode = 1; }
}'

echo "== python"
python3 -m py_compile tests/fake_ont.py

echo "== json"
jq empty "$PKG"/root/usr/share/luci/menu.d/*.json "$PKG"/root/usr/share/rpcd/acl.d/*.json

echo "== shellcheck"
if command -v shellcheck >/dev/null 2>&1; then
	SC=shellcheck
elif command -v podman >/dev/null 2>&1; then
	SC="podman run --rm -v $PWD:/w:Z -w /w docker.io/koalaman/shellcheck:stable"
else
	echo "shellcheck not found (install it or podman)" >&2
	exit 1
fi
# busybox ash supports `local`
$SC -s sh -e SC1008,SC2034,SC2154,SC3043 "$PKG/root/etc/init.d/ontmon"
$SC -s sh "$PKG/root/usr/libexec/ontmon/collectd-exec" \
	"$PKG/root/usr/libexec/ontmon/pkg-hook" \
	"$PKG/root/etc/uci-defaults/90_luci-ontmon" \
	scripts/*.sh

echo "all checks passed"
