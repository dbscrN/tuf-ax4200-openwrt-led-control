#!/bin/sh
# Removes ledctl and restores the default LED behaviour.
# Run on the router as root.

msg() { printf '\033[1m>>> %s\033[0m\n' "$1"; }

[ "$(id -u)" = 0 ] || { echo "Run as root"; exit 1; }

msg "Removing ledctl service"
if [ -x /etc/init.d/ledctl ]; then
	/etc/init.d/ledctl stop
	/etc/init.d/ledctl disable
	rm -f /etc/init.d/ledctl
fi
command -v mdio >/dev/null 2>&1 && mdio mt7530-0 mmd 0:31 0x21 0x8009 >/dev/null 2>&1
sed -i '\#^/etc/init.d/ledctl$#d; \#^/etc/rc.d/S99ledctl$#d' /etc/sysupgrade.conf

msg "Removing LED rules"
for sec in $(uci -q show system | sed -n 's/^system\.\(ledctl_[^=]*\)=led$/\1/p'); do
	uci delete "system.$sec"
	echo "  $sec"
done
uci commit system
/etc/init.d/led restart

if [ -f /etc/config/ledctl ]; then
	mv /etc/config/ledctl /tmp/ledctl.config.bak
	echo "Settings moved to /tmp/ledctl.config.bak"
fi

echo
echo "Done. Reboot to get all LEDs back to their default state."
echo "mdio-tools was left installed, remove it if not needed."
