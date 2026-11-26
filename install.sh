#!/bin/sh
# Installs ledctl: LED control for ASUS TUF-AX4200 on OpenWrt.
# Run on the router as root. Safe to run again, settings in
# /etc/config/ledctl are kept. Undo with uninstall.sh.
set -e

DIR=$(cd "$(dirname "$0")" && pwd)
BUS=mt7530-0

msg() { printf '\033[1m>>> %s\033[0m\n' "$1"; }

[ "$(id -u)" = 0 ] || { echo "Run as root"; exit 1; }

msg "Installing mdio-tools (needed for LAN port LEDs)"
if ! command -v mdio >/dev/null 2>&1; then
	if command -v apk >/dev/null 2>&1; then
		apk update >/dev/null && apk add mdio-tools
	else
		opkg update >/dev/null && opkg install mdio-tools
	fi
fi

if [ -e "/sys/class/mdio_bus/$BUS" ]; then
	echo "Switch LED register 0x21 = $(mdio $BUS mmd 0:31 0x21) (default 0x8009)"
else
	echo "WARNING: MDIO bus '$BUS' not found, LAN port LEDs won't be controlled."
	echo "Available buses: $(ls /sys/class/mdio_bus/ | tr '\n' ' ')"
fi

# leftovers of the earlier single-purpose version
if [ -x /etc/init.d/portled ]; then
	msg "Removing old portled service"
	/etc/init.d/portled stop || true
	/etc/init.d/portled disable || true
	rm -f /etc/init.d/portled
	sed -i '\#^/etc/init.d/portled$#d; \#^/etc/rc.d/S99portled$#d' /etc/sysupgrade.conf
fi
for sec in $(uci -q show system | sed -n 's/^system\.\(led_off_[^=]*\)=led$/\1/p'); do
	uci delete "system.$sec"
done
uci commit system

msg "Installing ledctl"
cp "$DIR/files/ledctl" /etc/init.d/ledctl
chmod +x /etc/init.d/ledctl
if [ -f /etc/config/ledctl ]; then
	echo "Keeping existing /etc/config/ledctl"
else
	cp "$DIR/files/ledctl.config" /etc/config/ledctl
fi
/etc/init.d/ledctl enable
/etc/init.d/ledctl restart

msg "Keeping the service across firmware upgrades"
for f in /etc/init.d/ledctl /etc/rc.d/S99ledctl; do
	grep -qx "$f" /etc/sysupgrade.conf || echo "$f" >> /etc/sysupgrade.conf
done

echo
echo "Done. Settings: /etc/config/ledctl, apply with: /etc/init.d/ledctl reload"
