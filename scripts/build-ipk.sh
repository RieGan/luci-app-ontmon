#!/bin/sh
# Build an architecture-independent .ipk without the OpenWrt SDK.
# Output: dist/luci-app-ontmon_<version>_all.ipk
set -eu

cd "$(dirname "$0")/.."
ROOT=$PWD
PKG=luci-app-ontmon
MK=$PKG/Makefile

mkvar() {
	sed -n "s/^$1:=//p" "$MK" | head -n1
}

PKG_VERSION=$(mkvar PKG_VERSION)
PKG_RELEASE=$(mkvar PKG_RELEASE)
VERSION="$PKG_VERSION-r$PKG_RELEASE"
LICENSE=$(mkvar PKG_LICENSE)
MAINTAINER=$(mkvar PKG_MAINTAINER)
URL=$(mkvar LUCI_URL)
TITLE=$(mkvar LUCI_TITLE)
DESCRIPTION=$(mkvar LUCI_DESCRIPTION)
DEPENDS="libc, $(mkvar LUCI_DEPENDS | tr -d '+' | sed 's/^ *//; s/ *$//; s/  */, /g')"

# Print the body of "define Package/$(PKG_NAME)/<name> ... endef", with $$ -> $
mkdefine() {
	awk -v name="$1" '
		$0 == "define Package/$(PKG_NAME)/" name { on = 1; next }
		on && $0 == "endef" { exit }
		on { gsub(/\$\$/, "$"); print }
	' "$MK"
}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

mkdir -p "$WORK/data/www" "$WORK/control"
cp -a "$PKG/htdocs/." "$WORK/data/www/"
cp -a "$PKG/root/." "$WORK/data/"

SIZE=$(du -sb "$WORK/data" | cut -f1)

cat >"$WORK/control/control" <<EOF
Package: $PKG
Version: $VERSION
Depends: $DEPENDS
Source: feeds/ontmon/$PKG
SourceName: $PKG
License: $LICENSE
Section: luci
URL: $URL
Maintainer: $MAINTAINER
Architecture: all
Installed-Size: $SIZE
Description:  $TITLE
 $DESCRIPTION
EOF

echo "/etc/config/ontmon" >"$WORK/control/conffiles"

# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' \
	'[ "${IPKG_NO_SCRIPT}" = "1" ] && exit 0' \
	'[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0' \
	'. ${IPKG_INSTROOT}/lib/functions.sh' \
	'default_postinst $0 $@' >"$WORK/control/postinst"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' \
	'[ -s ${IPKG_INSTROOT}/lib/functions.sh ] || exit 0' \
	'. ${IPKG_INSTROOT}/lib/functions.sh' \
	'default_prerm $0 $@' >"$WORK/control/prerm"
mkdefine postinst >"$WORK/control/postinst-pkg"
mkdefine prerm >"$WORK/control/prerm-pkg"
if [ ! -s "$WORK/control/postinst-pkg" ] || [ ! -s "$WORK/control/prerm-pkg" ]; then
	echo "failed to extract postinst/prerm from $MK" >&2
	exit 1
fi
chmod 0755 "$WORK/control/postinst" "$WORK/control/prerm" \
	"$WORK/control/postinst-pkg" "$WORK/control/prerm-pkg"

echo "2.0" >"$WORK/debian-binary"
TAR="tar --numeric-owner --owner=0 --group=0 --sort=name"
(cd "$WORK/data" && $TAR -czf "$WORK/data.tar.gz" .)
(cd "$WORK/control" && $TAR -czf "$WORK/control.tar.gz" .)

mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/${PKG}_${VERSION}_all.ipk"
(cd "$WORK" && $TAR -czf "$OUT" ./debian-binary ./data.tar.gz ./control.tar.gz)
echo "$OUT"
