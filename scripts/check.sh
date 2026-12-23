#!/bin/sh
# Static checks and unit tests. Run from anywhere.
set -eu

cd "$(dirname "$0")/.."
PKG=luci-app-ontmon

echo "== lua unit tests"
lua5.1 tests/run.lua

echo "== js syntax"
# LuCI views use a top-level `return`, so wrap each file in a function body.
find "$PKG/htdocs" -name '*.js' -print0 | xargs -0 node -e '
for (const f of process.argv.slice(1)) {
	try { new Function(require("fs").readFileSync(f, "utf8")); }
	catch (e) { console.error(f + ": " + e.message); process.exitCode = 1; }
}'

echo "== lua syntax (daemon)"
luac5.1 -p "$PKG/root/usr/sbin/ontmon" "$PKG"/root/usr/lib/lua/ontmon/*.lua 2>/dev/null ||
	lua5.1 -e 'for _, f in ipairs(arg) do assert(loadfile(f)) end' \
		"$PKG/root/usr/sbin/ontmon" "$PKG"/root/usr/lib/lua/ontmon/*.lua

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
