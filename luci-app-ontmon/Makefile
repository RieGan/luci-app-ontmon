#
# Copyright (C) 2026 RieGan <riegan@riegan.dev>
#
# Licensed under the Apache License, Version 2.0.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-ontmon
PKG_VERSION:=1.0.1
PKG_RELEASE:=1
PKG_LICENSE:=Apache-2.0
PKG_MAINTAINER:=RieGan <riegan@riegan.dev>

LUCI_TITLE:=LuCI ONT optical monitor (Huawei telnet CLI)
LUCI_DESCRIPTION:=Monitors RX/TX optical power, temperature, voltage and bias of a Huawei ONT over a persistent telnet session, with syslog alerts and collectd graphs.
LUCI_DEPENDS:=+luci-base +ucode +ucode-mod-fs +ucode-mod-log +ucode-mod-socket +jsonfilter +luci-app-statistics +collectd-mod-exec
LUCI_PKGARCH:=all
LUCI_URL:=https://github.com/RieGan/luci-app-ontmon
LUCI_MAINTAINER:=$(PKG_MAINTAINER)

define Package/luci-app-ontmon/conffiles
/etc/config/ontmon
endef

define Package/$(PKG_NAME)/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	/usr/libexec/ontmon/pkg-hook restart-stats
}
exit 0
endef

define Package/$(PKG_NAME)/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || [ "$${PKG_UPGRADE}" = "1" ] || {
	/usr/libexec/ontmon/pkg-hook unregister
	/usr/libexec/ontmon/pkg-hook restart-stats
}
exit 0
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
